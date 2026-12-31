using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Structs.Discord;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Core.Constants;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds for and about a guild that the bot joins, is in or leaves.
/// </summary>
internal static class GuildEmbeds
{
    public static DiscordEmbed BuildAzzyAddedEmbed()
    {
        const string Title = "Thanks For Adding Me To Your Server!";
        const string Description = GeneralTextConstants.GuildJoinLegals;

        Dictionary<string, EmbedField> fields = new(1, StringComparer.Ordinal)
        {
            ["Setup Instructions"] = new($"[Set-up guide]({EmbedBuilder.SetupInstructions})")
        };

        return EmbedBuilder.CreateBasicEmbed(Title, Description, DiscordColor.SpringGreen, fields: fields);
    }

    public static DiscordEmbed BuildAzzyInactiveGuildEmbed(in AzzyInactiveGuild inactive, in DateTimeOffset leaveDate, in DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(inactive.Guild, nameof(inactive));

        const string Title = "Configuration Reminder";
        int days = (inactive.HasAcceptedLegals) ? 7 : 3;
        DateTimeOffset end = (leaveDate != DateTimeOffset.MinValue) ? leaveDate : now.AddDays(days);
        long timestamp = end.ToUnixTimeSeconds();

        StringBuilder message = new();
        message.AppendLine(GeneralTextConstants.ReminderBegin);
        if (!inactive.HasAcceptedLegals)
        {
            message.Append(GeneralTextConstants.ReminderLegals);
            message.Append(' ');
            message.AppendLine(GeneralTextConstants.ReminderLegalsFix);
        }

        if (!inactive.HasConfig)
        {
            message.Append(GeneralTextConstants.ReminderConfig);
            message.Append(' ');
            message.AppendLine(GeneralTextConstants.ReminderConfigFix);
        }

        message.AppendLine(GeneralTextConstants.ReminderForceLeaveThreat.Replace("{%TIMEFRAME%}", string.Create(CultureInfo.InvariantCulture, $"<t:{timestamp}:R>"), StringComparison.Ordinal));

        EmbedAuthor author = new()
        {
            IconUrl = inactive.Guild.IconUrl,
            Name = inactive.Guild.Name
        };

        return EmbedBuilder.CreateBasicEmbed(Title, message.ToString(), DiscordColor.Orange, author: author);
    }

    public static Task<DiscordEmbed> BuildGuildAddedEmbedAsync(DiscordGuild guild, bool getInfo = false)
    {
        ArgumentNullException.ThrowIfNull(guild);

        return BuildGuildAddedEmbedCoreAsync(guild, getInfo);
    }

    private static async Task<DiscordEmbed> BuildGuildAddedEmbedCoreAsync(DiscordGuild guild, bool getInfo)
    {
        string title = (getInfo) ? "Guild Information" : "Guild Added";
        string description = (getInfo)
            ? $"Here is everything I know about **{guild.Name}**"
            : $"I was added to **{guild.Name}**.";

        DiscordMember owner = await guild.GetGuildOwnerAsync();

        Dictionary<string, EmbedField> fields = new(4, StringComparer.Ordinal)
        {
            ["Guild ID"] = new(guild.Id.ToString(CultureConstants.UserText)),
            ["Creation Date"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{guild.CreationTimestamp.ToUnixTimeSeconds()}>")),
            ["Owner"] = new($"{owner.DisplayName} ({owner.Id})", isInline: true),
            ["Members"] = new(guild.MemberCount.ToString(CultureConstants.UserText), isInline: true)
        };

        return EmbedBuilder.CreateBasicEmbed(title, description, DiscordColor.Gold, thumbnailUrl: guild.IconUrl, fields: fields);
    }

    public static DiscordEmbed BuildGuildRemovedEmbed(ulong guildId, in DateTimeOffset now, DiscordGuild? guild = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(guildId);

        const string Title = "Guild Removed";
        string description = $"I was removed from **{((!string.IsNullOrEmpty(guild?.Name)) ? guild.Name : guildId)}**.";

        Dictionary<string, EmbedField> fields = new(3, StringComparer.Ordinal);
        if (guild is not null)
        {
            fields.Add("Guild ID", new(guild.Id.ToString(CultureConstants.UserText)));
            fields.Add("Removal Date", new(string.Create(CultureInfo.InvariantCulture, $"<t:{now.ToUnixTimeSeconds()}>")));
            fields.Add("Owner", new(guild.OwnerId.ToString(CultureConstants.UserText)));
        }

        return EmbedBuilder.CreateBasicEmbed(Title, description, DiscordColor.Gold, fields: fields);
    }
}
