using System;
using System.Collections.Concurrent;
using System.Diagnostics.CodeAnalysis;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;

namespace AzzyBot.Bot.IntegrationTests;

/// <summary>
/// Takes the place of the network below every HTTP client of the bot, so that no request leaves the computer.
/// </summary>
internal sealed class FakeInternet(FakeDiscordApi discord, FakeAzuraCast azuraCast) : HttpMessageHandler
{
    private readonly ConcurrentDictionary<string, FakeAttachment> _attachments = [with(StringComparer.Ordinal)];

    public void Offer(FakeAttachment attachment)
        => _attachments[attachment.Address.AbsoluteUri] = attachment;

    [SuppressMessage("Reliability", "CA2000:Dispose objects before losing scope", Justification = "The client that sent the request owns the response (2027-01-01).")]
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(request);

        return request.RequestUri?.Host switch
        {
            FakeDiscordApi.Host => await discord.AnswerAsync(request, cancellationToken),
            FakeAzuraCast.Host or FakeAzuraCast.OtherHost => await azuraCast.AnswerAsync(request, cancellationToken),
            FakeAttachment.Host => Download(request.RequestUri),
            _ => throw new HttpRequestException(HttpRequestError.NameResolutionError, $"There is no stand-in for {request.RequestUri?.Host}.")
        };
    }

    private HttpResponseMessage Download(Uri address)
        => (_attachments.TryGetValue(address.AbsoluteUri, out FakeAttachment? attachment))
            ? new(HttpStatusCode.OK) { Content = new ReadOnlyMemoryContent(attachment.Content) }
            : new(HttpStatusCode.NotFound);
}
