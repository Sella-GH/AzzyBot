using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.IntegrationTests;
using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Net.Gateway;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Http;

using NCronJob;

using Npgsql;

using Xunit;

[assembly: AssemblyFixture(typeof(BotFixture))]

namespace AzzyBot.Bot.IntegrationTests;

/// <summary>
/// Runs the program of the bot once for all tests, with a stand-in for Discord and AzuraCast and a new database.
/// </summary>
public sealed class BotFixture : IAsyncLifetime
{
    /// <summary>
    /// The connection string of a PostgreSQL server on which the tests may create a database.
    /// </summary>
    private const string DatabaseVariable = "AZZYBOT_TEST_DATABASE";

    /// <summary>
    /// The number of a station that takes uploads, and of one that does not.
    /// </summary>
    internal const int UploadStationId = 1;
    internal const int ReadOnlyStationId = 2;
    internal const string UploadPath = "Listeners";

    private static readonly TimeSpan StartLimit = TimeSpan.FromMinutes(1);
    private static readonly TimeSpan AnswerLimit = TimeSpan.FromSeconds(15);
    private readonly string _databaseName = $"azzybot_test_{Guid.NewGuid():N}";
    private readonly FakeDiscordApi _discord = new();
    private readonly FakeGateway _gateway = new();
    private readonly FakeInternet _internet;
    private NpgsqlConnectionStringBuilder? _server;
    private IHostApplicationLifetime? _lifetime;
    private IInstantJobRegistry? _jobs;
    private Task _program = Task.CompletedTask;

    public BotFixture()
        => _internet = new(_discord, AzuraCast);

    internal FakeAzuraCast AzuraCast { get; } = new();

    /// <summary>
    /// Gets what the bot stored, for the tests of the commands that change it.
    /// </summary>
    /// <exception cref="InvalidOperationException">The bot has not started yet.</exception>
    internal IDbActions DbActions
    {
        get => field ?? throw new InvalidOperationException("The bot has not started yet.");
        private set;
    }

    /// <summary>
    /// Gets the messages that the bot sent on its own, where the channel to a member has the number of the member.
    /// </summary>
    internal IReadOnlyCollection<JsonObject> SentMessages
        => _discord.SentMessages;

    /// <summary>
    /// Gets the numbers of the messages in channels that the bot deleted.
    /// </summary>
    internal IReadOnlyCollection<string> DeletedMessages
        => _discord.DeletedMessages;

    public async ValueTask InitializeAsync()
    {
        string connection = Environment.GetEnvironmentVariable(DatabaseVariable)
            ?? throw new InvalidOperationException($"Set {DatabaseVariable} to the connection string of a PostgreSQL server for tests.");

        _server = [with(connection)];
        using CancellationTokenSource limit = new(StartLimit);
        await WriteSettingsAsync(_server, limit.Token);

        HostObserver observer = new(ReplaceNetwork);
        using (DiagnosticListener.AllListeners.Subscribe(observer))
        {
            _program = Program.Main([]);
            await Task.WhenAny(observer.Host, _program).WaitAsync(limit.Token);
        }

        // The program ends early and without an exception when it refuses its settings.
        if (!observer.Host.IsCompletedSuccessfully)
        {
            await _program;
            throw new InvalidOperationException("The bot ended before it built its host.");
        }

        IHost host = await observer.Host;
        _lifetime = host.Services.GetRequiredService<IHostApplicationLifetime>();
        _jobs = host.Services.GetRequiredService<IInstantJobRegistry>();
        await WaitForCommandsAsync(host, limit.Token);
        DbActions = host.Services.GetRequiredService<IDbActions>();
        await AcceptLegalTermsAsync(FakeServer.ServerId, limit.Token);
        await AddInstanceAsync(FakeServer.ServerId, limit.Token);
    }

    public async ValueTask DisposeAsync()
    {
        try
        {
            _lifetime?.StopApplication();
            await _program;
        }
        finally
        {
            _gateway.Dispose();
            _internet.Dispose();
            if (_server is not null)
                await DropDatabaseAsync(_server);
        }
    }

    /// <summary>
    /// Brings the bot to a new server that accepted the legal terms, for a test that changes the settings of its server.
    /// </summary>
    internal async Task<ulong> AddServerAsync(CancellationToken cancellationToken)
    {
        ulong serverId = await AddServerWithoutLegalTermsAsync(cancellationToken);
        await AcceptLegalTermsAsync(serverId, cancellationToken);

        return serverId;
    }

    /// <summary>
    /// Brings the bot to a new server on which nobody has accepted the legal terms yet.
    /// </summary>
    internal async Task<ulong> AddServerWithoutLegalTermsAsync(CancellationToken cancellationToken)
        => await AddServerAsync(FakeServer.CreateServer, cancellationToken);

    /// <summary>
    /// Brings the bot to a new server that accepted the legal terms, and that has a voice channel with a listener.
    /// </summary>
    internal async Task<ulong> AddServerWithVoiceAsync(CancellationToken cancellationToken)
    {
        ulong serverId = await AddServerAsync(FakeServer.CreateServerWithVoice, cancellationToken);
        await AcceptLegalTermsAsync(serverId, cancellationToken);

        return serverId;
    }

    /// <summary>
    /// Brings the bot to a new server whose owner takes no messages from it.
    /// </summary>
    internal async Task<ulong> AddServerWithClosedOwnerAsync(CancellationToken cancellationToken)
        => await AddServerAsync(FakeServer.CreateServerWithClosedOwner, cancellationToken);

    private async Task<ulong> AddServerAsync(Func<ulong, JsonObject> create, CancellationToken cancellationToken)
    {
        ulong serverId = ulong.Parse(_discord.CreateId(), CultureInfo.InvariantCulture);
        await _gateway.DispatchAsync("GUILD_CREATE", create(serverId), cancellationToken);
        // The bot creates the same record when it finds the server, and whoever comes second changes nothing.
        await DbActions.CreateGuildAsync(serverId, cancellationToken);

        return serverId;
    }

    /// <summary>
    /// Brings the bot to a new server that has an instance with two stations.
    /// </summary>
    internal async Task<ulong> AddServerWithInstanceAsync(CancellationToken cancellationToken)
    {
        ulong serverId = await AddServerAsync(cancellationToken);
        await AddInstanceAsync(serverId, cancellationToken);

        return serverId;
    }

    /// <summary>
    /// Adds a station to the home server of the bot, for a test that changes its station.
    /// </summary>
    /// <param name="apiKey">The key of the station, or <see langword="null"/> when it uses the one of the instance.</param>
    /// <param name="cancellationToken">Ends the work early.</param>
    /// <returns>The number of the station, which no other test has.</returns>
    internal async Task<int> AddStationAsync(string? apiKey, CancellationToken cancellationToken)
        => await AddStationAsync(FakeServer.ServerId, apiKey, cancellationToken);

    /// <summary>
    /// Adds a station to a server with an instance and returns its number, which no other test has.
    /// </summary>
    internal async Task<int> AddStationAsync(ulong serverId, string? apiKey, CancellationToken cancellationToken)
    {
        int id = int.Parse(_discord.CreateId(), CultureInfo.InvariantCulture);
        await DbActions.CreateAzuraCastStationAsync(serverId, CreateStation(id, uploadChannelId: null, apiKey), cancellationToken);

        return id;
    }

    /// <summary>
    /// Sends a slash command to the bot and returns the message with which it answers.
    /// </summary>
    /// <exception cref="ArgumentException">The bot registered no such command.</exception>
    /// <exception cref="TimeoutException">The bot did not answer.</exception>
    internal async Task<JsonObject> RunAsync(SlashCommandCall call, CancellationToken cancellationToken)
    {
        FakeInteraction interaction = await SendAsync(call, cancellationToken);

        return await interaction.WaitForAnswerAsync(cancellationToken);
    }

    /// <summary>
    /// Sends a slash command to the bot and returns what happened with it once the bot has answered.
    /// </summary>
    /// <exception cref="ArgumentException">The bot registered no such command.</exception>
    /// <exception cref="TimeoutException">The bot did not answer.</exception>
    internal async Task<FakeInteraction> SendAsync(SlashCommandCall call, CancellationToken cancellationToken)
    {
        string group = call.Name.Split(' ')[0];
        JsonObject command = _discord.FindCommand(group) ?? throw new ArgumentException($"The bot registered no command {group}.", nameof(call));
        if (call.Attachment is not null)
            _internet.Offer(call.Attachment);

        string id = _discord.CreateId();
        FakeInteraction interaction = _discord.AddInteraction(id);
        await _gateway.DispatchAsync("INTERACTION_CREATE", InteractionFactory.Create(call, command, id, _discord.CreateId()), cancellationToken);

        using CancellationTokenSource limit = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        limit.CancelAfter(AnswerLimit);
        try
        {
            await interaction.WaitForAnswerAsync(limit.Token);

            return interaction;
        }
        catch (OperationCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            throw new TimeoutException($"The bot did not answer /{call.Name}. It acknowledged the command: {interaction.IsAcknowledged}. Requests without a stand-in: {string.Join(", ", _discord.UnknownRequests)}.", exception);
        }
    }

    /// <summary>
    /// Starts the job that renews the now playing messages of the stations, without waiting for the next minute.
    /// </summary>
    internal void RunNowPlayingJob()
        => _jobs!.RunInstantJob<AzuraPersistentNowPlayingJob>(token: CancellationToken.None);

    /// <summary>
    /// Returns what the bot suggests to a person who is typing in an option.
    /// </summary>
    /// <exception cref="TimeoutException">The bot did not answer.</exception>
    internal async Task<IReadOnlyList<JsonNode>> SuggestAsync(SlashCommandCall call, CancellationToken cancellationToken)
    {
        JsonObject answer = await RunAsync(call, cancellationToken);

        return [.. answer["choices"]!.AsArray().Select(static choice => choice!)];
    }

    /// <summary>
    /// Lets members click the button of an answer, in this order, until the bot changes the message.
    /// The bot listens to clicks only a moment after it has shown the button, so an early click has no effect.
    /// </summary>
    /// <exception cref="TimeoutException">No click changed the message.</exception>
    internal async Task<ButtonResult> ClickAsync(SlashCommandCall call, FakeInteraction interaction, IReadOnlyList<ulong> userIds, CancellationToken cancellationToken)
    {
        List<(ulong UserId, FakeInteraction Click)> clicks = [];
        using CancellationTokenSource limit = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        limit.CancelAfter(AnswerLimit);
        using PeriodicTimer timer = new(TimeSpan.FromMilliseconds(50));
        try
        {
            while (!interaction.Change.IsCompleted)
            {
                foreach (ulong userId in userIds)
                {
                    string id = _discord.CreateId();
                    clicks.Add((userId, _discord.AddInteraction(id)));
                    await _gateway.DispatchAsync("INTERACTION_CREATE", InteractionFactory.CreateClick(call, interaction.Message, userId, id), limit.Token);
                }

                await timer.WaitForNextTickAsync(limit.Token);
            }
        }
        catch (OperationCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            throw new TimeoutException($"No click on the button of /{call.Name} changed the message.", exception);
        }

        JsonObject message = await interaction.Change;

        return new(message, clicks.Where(static click => click.Click.IsAcknowledged).Select(static click => click.UserId).ToHashSet());
    }

    /// <summary>
    /// Waits until the bot has sent such a message on its own, which can be after the answer to a command.
    /// </summary>
    /// <exception cref="TimeoutException">The bot sent no such message.</exception>
    internal async Task<JsonObject> WaitForMessageAsync(Func<JsonObject, bool> isExpected, CancellationToken cancellationToken)
    {
        using CancellationTokenSource limit = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        limit.CancelAfter(AnswerLimit);
        using PeriodicTimer timer = new(TimeSpan.FromMilliseconds(50));
        try
        {
            while (true)
            {
                if (_discord.SentMessages.FirstOrDefault(isExpected) is JsonObject message)
                    return message;

                await timer.WaitForNextTickAsync(limit.Token);
            }
        }
        catch (OperationCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            throw new TimeoutException($"The bot did not send the expected message. It sent {_discord.SentMessages.Count} other ones.", exception);
        }
    }

    private void ReplaceNetwork(IServiceCollection services)
    {
        services.AddTransient<ITransportService>(_ => _gateway);
        services.ConfigureAll<HttpClientFactoryOptions>(options => options.HttpMessageHandlerBuilderActions.Add(builder => builder.PrimaryHandler = _internet));
    }

    /// <summary>
    /// Writes the settings over those that the build copied beside the tests, which can be the real ones of a developer.
    /// </summary>
    private async Task WriteSettingsAsync(NpgsqlConnectionStringBuilder server, CancellationToken cancellationToken)
    {
        JsonObject settings = new()
        {
            ["AzzyBotSettings"] = new JsonObject()
            {
                ["BotToken"] = "no-real-token",
                ["ServerId"] = FakeServer.ServerId,
                ["ErrorChannelId"] = FakeServer.ErrorChannelId,
                ["NotificationChannelId"] = FakeServer.NotificationChannelId,
                ["AllowedPrivateHosts"] = new JsonArray(FakeAzuraCast.OtherHost)
            },
            ["DatabaseSettings"] = new JsonObject()
            {
                ["EncryptionKey"] = new string('k', 32),
                ["Host"] = server.Host,
                ["Port"] = server.Port,
                ["User"] = server.Username,
                ["Password"] = server.Password,
                ["DatabaseName"] = _databaseName
            },
            ["DiscordStatusSettings"] = new JsonObject() { ["Activity"] = 2, ["Doing"] = "Music", ["Status"] = 1 },
            // The stand-in for the network knows no Lavalink, so the bot runs as it does while that is offline.
            ["MusicStreamingSettings"] = new JsonObject() { ["LavalinkHost"] = "localhost", ["LavalinkPort"] = 1 },
            ["CoreUpdaterSettings"] = new JsonObject() { ["DisplayChangelog"] = false, ["DisplayInstructions"] = false }
        };

        string directory = Path.Join(AppContext.BaseDirectory, "Settings");
        Directory.CreateDirectory(directory);
        await File.WriteAllTextAsync(Path.Join(directory, GetSettingsFileName()), settings.ToJsonString(), cancellationToken);
    }

    /// <summary>
    /// Gets the name of the settings file that <see cref="Program"/> reads here, which is another one inside a container.
    /// </summary>
    private static string GetSettingsFileName()
    {
#if DEBUG
        return "AzzyBotSettings-Dev.json";
#else
        bool isRunningInContainer = string.Equals(Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER"), "true", StringComparison.OrdinalIgnoreCase);

        return (isRunningInContainer) ? "AzzyBotSettings-Docker.json" : "AzzyBotSettings.json";
#endif
    }

    /// <summary>
    /// Waits until the library knows the numbers of the registered commands, for which it gives no signal.
    /// </summary>
    /// <exception cref="InvalidOperationException">The bot stopped first.</exception>
    private async Task WaitForCommandsAsync(IHost host, CancellationToken cancellationToken)
    {
        SlashCommandProcessor processor = host.Services.GetRequiredService<CommandsExtension>().GetProcessor<SlashCommandProcessor>();
        using PeriodicTimer timer = new(TimeSpan.FromMilliseconds(50));
        while (processor.ApplicationCommandMapping.Count is 0)
        {
            if (_program.IsCompleted)
            {
                await _program;
                throw new InvalidOperationException("The bot stopped before it registered its commands.");
            }

            await timer.WaitForNextTickAsync(cancellationToken);
        }
    }

    [SuppressMessage("Security", "CA2100:Review SQL queries for security vulnerabilities", Justification = "PostgreSQL takes no parameter for a name, and the tests made this one (2027-01-01).")]
    private async Task DropDatabaseAsync(NpgsqlConnectionStringBuilder server)
    {
        NpgsqlConnection.ClearAllPools();
        await using NpgsqlConnection connection = new(server.ConnectionString);
        await connection.OpenAsync(CancellationToken.None);
        await using NpgsqlCommand command = new($"""DROP DATABASE IF EXISTS "{_databaseName}" WITH (FORCE)""", connection);
        await command.ExecuteNonQueryAsync(CancellationToken.None);
    }

    private async Task AcceptLegalTermsAsync(ulong serverId, CancellationToken cancellationToken)
    {
        // The bot creates the same record when it finds the server, and whoever comes second changes nothing.
        await DbActions.CreateGuildAsync(serverId, cancellationToken);
        GuildUpdate acceptance = new() { LegalsAccepted = true };
        await DbActions.UpdateGuildAsync(serverId, acceptance, cancellationToken);
    }

    private async Task AddInstanceAsync(ulong serverId, CancellationToken cancellationToken)
    {
        AzuraCastSetup instance = new()
        {
            BaseUrl = new($"https://{FakeAzuraCast.Host}/"),
            ApiKey = "no-real-key",
            InstanceAdminGroup = FakeServer.AdminRoleId,
            NotificationId = FakeServer.NotificationChannelId,
            OutagesId = FakeServer.NotificationChannelId,
            ServerStatus = false,
            Updates = false,
            Changelog = false
        };
        await DbActions.CreateAzuraCastAsync(serverId, instance, cancellationToken);
        await DbActions.UpdateAzuraCastAsync(serverId, isOnline: true, cancellationToken: cancellationToken);
        await DbActions.CreateAzuraCastStationAsync(serverId, CreateStation(UploadStationId, FakeServer.UploadChannelId), cancellationToken);
        await DbActions.CreateAzuraCastStationAsync(serverId, CreateStation(ReadOnlyStationId, uploadChannelId: null), cancellationToken);
    }

    private static AzuraCastStationSetup CreateStation(int id, ulong? uploadChannelId, string? apiKey = null)
        => new()
        {
            StationId = id,
            ApiKey = apiKey,
            StationAdminGroup = FakeServer.StationAdminRoleId,
            StationDjGroup = FakeServer.DjRoleId,
            RequestsId = FakeServer.GeneralChannelId,
            ShowPlaylist = false,
            FileChanges = false,
            FileUploadId = uploadChannelId,
            FileUploadPath = UploadPath
        };
}
