using System;

using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.Tests.Extensions.General;

/// <summary>
/// A host of the bot that is built to resolve from and never started.
/// </summary>
public sealed class NeverStartedHost(IHost host) : IDisposable
{
    public IServiceProvider Services
        => host.Services;

    public void Dispose()
    {
        try
        {
            host.Dispose();
        }
        catch (AggregateException)
        {
            // The library cannot disconnect a Discord client that never connected, so its disposal throws.
        }
    }
}
