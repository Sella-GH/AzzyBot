using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// What the bot did after clicks on a button.
/// </summary>
/// <param name="Message">What the message shows after the click that counted.</param>
/// <param name="AnsweredUserIds">The members to whose clicks the bot answered.</param>
internal sealed record class ButtonResult(JsonObject Message, IReadOnlySet<ulong> AnsweredUserIds);
