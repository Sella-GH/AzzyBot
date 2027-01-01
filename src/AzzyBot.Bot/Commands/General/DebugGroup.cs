using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.Net.Quic;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.General;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Choices.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ArgumentModifiers;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.General;

[Command("debug")]
[RequireGuild]
[RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
[DiscordAdministratorCheck(DefersAnswer = false)]
internal sealed class DebugGroup(ILogger<DebugGroup> logger, IDbActions dbActions, IWebRequestService webRequestService, TimeProvider timeProvider)
{
    private readonly ILogger<DebugGroup> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IWebRequestService _webRequestService = webRequestService;
    private readonly TimeProvider _timeProvider = timeProvider;

    [Command("cluster-logging")]
    [Description("Test the logging file rotation feature of the bot.")]
    public ValueTask DebugClusterLoggingAsync
    (
        SlashCommandContext context,
        [Description("Set the amount of log entries to be written.")] int logAmount = 1000000
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return DebugClusterLoggingCoreAsync(context, logAmount);
    }

    private async ValueTask DebugClusterLoggingCoreAsync(SlashCommandContext context, int logAmount)
    {
        _logger.CommandRequested(nameof(DebugClusterLoggingAsync), context.User.Username);

        await context.DeferResponseAsync();
        for (int i = 0; i < logAmount; i++)
        {
            _logger.ClusterLoggingTest(i);
        }

        await context.EditResponseAsync("Cluster logging test was successful!");
    }

    [Command("database-concurrency")]
    [Description("Test the database concurrency feature of the bot.")]
    public ValueTask DebugDatabaseConcurrencyAsync
    (
        SlashCommandContext context,
        [Description("Select the Guild to test the concurrency.")][SlashAutoCompleteProvider<GuildsAutocomplete>] string serverId
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return DebugDatabaseConcurrencyCoreAsync(context, serverId);
    }

    [SuppressMessage("Design", "CA1031:Do not catch general exception types", Justification = "Debug test")]
    private async ValueTask DebugDatabaseConcurrencyCoreAsync(SlashCommandContext context, string serverId)
    {
        _logger.CommandRequested(nameof(DebugDatabaseConcurrencyAsync), context.User.Username);

        if (!ulong.TryParse(serverId, out ulong guildIdValue))
        {
            await context.RespondAsync(GeneralTextConstants.GuildIdInvalid);
            return;
        }

        await context.DeferResponseAsync();

        StringBuilder stringBuilder = new();
        stringBuilder.AppendLine(CultureConstants.UserText, $"GuildId is {serverId}");
        stringBuilder.AppendLine("Checking if guild exists.");

        GuildEntity? guild = await _dbActions.ReadGuildAsync(guildIdValue);
        if (guild is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.GuildNotFound);
            return;
        }

        stringBuilder.AppendLine("Guild exists, setting up the test.");

        async Task ChangeGuildValuesAsync(GuildEntity guildEntity, int value)
        {
            if (value is 1)
            {
                GuildUpdate guildUpdate = new() { UpdateLastPermissionCheck = true };
                await _dbActions.UpdateGuildAsync(guildEntity.UniqueId, guildUpdate);
                stringBuilder.AppendLine("Changed LastPermissionCheck to true");
            }
            else if (value is 2)
            {
                GuildUpdate guildUpdate = new() { LegalsAccepted = true };
                await _dbActions.UpdateGuildAsync(guildEntity.UniqueId, guildUpdate);
                stringBuilder.AppendLine("Changed LegalsAccepted to true");
            }
        }

        IReadOnlyList<Task> tasks = [
            ChangeGuildValuesAsync(guild, 1),
            ChangeGuildValuesAsync(guild, 2)
        ];

        stringBuilder.AppendLine("Starting the concurrency test");

        try
        {
            await Task.WhenAll(tasks);
            stringBuilder.AppendLine("Concurrency test was successful!");
        }
        catch (Exception exception)
        {
            stringBuilder.AppendLine(CultureConstants.UserText, $"Concurrency test failed with the following exception: {exception.Message}");
        }

        await context.EditResponseAsync(stringBuilder.ToString());
    }

    [Command("encrypt-decrypt")]
    [Description("Test the encryption and decryption features of the bot.")]
    public ValueTask DebugEncryptDecryptAsync
    (
        SlashCommandContext context,
        [Description("Enter the text which should be encrypted and decrypted again.")][MinMaxLength(0, 1000)] string text
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return DebugEncryptDecryptCoreAsync(context, text);
    }

    private async ValueTask DebugEncryptDecryptCoreAsync(SlashCommandContext context, string text)
    {
        _logger.CommandRequested(nameof(DebugEncryptDecryptAsync), context.User.Username);

        await context.DeferResponseAsync();

        string encrypted = Crypto.Encrypt(text);
        string decrypted = Crypto.Decrypt(encrypted);

        await context.EditResponseAsync($"Original: {text}\nEncrypted: {encrypted}\nDecrypted: {decrypted}");
    }

    [Command("trigger-exception")]
    [Description("Triggers an InvalidOperationException to test if the error reporting system works.")]
    public ValueTask DebugTriggerExceptionAsync
    (
        SlashCommandContext context,
        [Description("Enable to defer the message before throwing the exception.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int throwAfterDefering = 0,
        [Description("Enable to throw the exception after a reply was already made.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int afterReply = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return DebugTriggerExceptionCoreAsync(context, throwAfterDefering, afterReply);
    }

    private async ValueTask DebugTriggerExceptionCoreAsync(SlashCommandContext context, int throwAfterDefering, int afterReply)
    {
        _logger.CommandRequested(nameof(DebugTriggerExceptionAsync), context.User.Username);

        if (throwAfterDefering is 1)
            await context.DeferResponseAsync();

        if (afterReply is 1 && throwAfterDefering is not 1)
            await context.RespondAsync("This is a debug reply");

        if (afterReply is 1 && throwAfterDefering is 1)
            await context.EditResponseAsync("This is a debug reply edit");

        throw new InvalidOperationException("This is a debug exception.");
    }

    [Command("webservice-tests")]
    [Description("Test if the bot is able to resolve connections to external websites.")]
    public ValueTask DebugWebServiceTestsAsync
    (
        SlashCommandContext context,
        [Description("Enter a valid url like the following: https://google.com")] Uri url
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return DebugWebServiceTestsCoreAsync(context, url);
    }

    private async ValueTask DebugWebServiceTestsCoreAsync(SlashCommandContext context, Uri url)
    {
        _logger.CommandRequested(nameof(DebugWebServiceTestsAsync), context.User.Username);

        await context.DeferResponseAsync(ephemeral: true);

        AzzyDebugWebRequest request = await _webRequestService.DebugGetWebAsync(url);
        string description = DescribeRequest(in request);

        if (string.IsNullOrEmpty(request.Content))
        {
            await context.EditResponseAsync(description);
            return;
        }

        string fileName = string.Create(CultureInfo.InvariantCulture, $"WebRequestDebug_{_timeProvider.GetUtcNow():yyyy-MM-dd_HH-mm-ss-fffffff}.txt");
        using TemporaryFolder folder = new();
        string filePath = Path.Join(folder.FullName, "response.txt");
        await FileSharedUtils.WriteToFileAsync(filePath, request.Content);
        await using MessageAttachments file = new(filePath, fileName);
        DiscordMessageBuilder builder = new();
        bool isAttached = file.AttachTo(builder, FileSizeConstants.DiscordFileSize);
        builder.WithContent((isAttached) ? description : $"{description}\n{GeneralTextConstants.FileTooBigForDiscord}");
        await context.EditResponseAsync(builder);
    }

    private static string DescribeRequest(in AzzyDebugWebRequest request)
    {
        StringBuilder stringBuilder = new();
        stringBuilder.AppendLine(CultureConstants.UserText, $"Request Uri: {request.RequestUri}");
        stringBuilder.AppendLine(CultureConstants.UserText, $"Method: {request.Method}");
        stringBuilder.AppendLine(CultureConstants.UserText, $"QUIC Support: {QuicConnection.IsSupported}");
        stringBuilder.AppendLine(CultureConstants.UserText, $"Version: {request.HttpVersion}");
        stringBuilder.AppendLine(CultureConstants.UserText, $"Status Code: {request.StatusCode}");
        foreach (KeyValuePair<string, IEnumerable<string>> header in request.RequestHeaders)
        {
            stringBuilder.AppendLine(CultureConstants.UserText, $"Request Header: {header.Key} - {string.Join(", ", header.Value)}");
        }

        foreach (KeyValuePair<string, IEnumerable<string>> header in request.ResponseHeaders)
        {
            stringBuilder.AppendLine(CultureConstants.UserText, $"Response Header: {header.Key} - {string.Join(", ", header.Value)}");
        }

        stringBuilder.AppendLine(CultureConstants.UserText, $"Retries: {request.Retries}");

        return stringBuilder.ToString();
    }
}
