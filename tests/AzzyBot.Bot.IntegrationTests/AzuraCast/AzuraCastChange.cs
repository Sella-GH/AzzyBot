namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// A request with which the bot changes something in an instance.
/// </summary>
internal sealed record class AzuraCastChange(string Method, string Path, string Body);
