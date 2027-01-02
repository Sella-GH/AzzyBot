using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading.Tasks;

using SharedCode.Testing;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// Makes a handler that answers every request with the next response of a fixed sequence.
/// </summary>
internal static class FakeResponseSequence
{
    public static FakeHttpHandler Answering(IEnumerable<FakeResponse> responses)
    {
        Queue<FakeResponse> left = new(responses);

        return new((_, cancellationToken) =>
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (!left.TryDequeue(out FakeResponse? next))
                throw new InvalidOperationException("No response is left.");

            if (next.Failure is not null)
                return Task.FromException<HttpResponseMessage>(next.Failure);

            HttpResponseMessage response = new(next.StatusCode)
            {
                Content = new StringContent(next.Content)
            };
            response.Headers.RetryAfter = next.RetryAfter;

            return Task.FromResult(response);
        });
    }
}
