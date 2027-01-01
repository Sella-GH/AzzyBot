using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading.Tasks;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.IntegrationTests;

/// <summary>
/// Reaches the host that the program of the bot builds, through the events that the host announces for tools.
/// </summary>
// WebApplicationFactory of ASP.NET Core works in the same way, but only for a web application.
internal sealed class HostObserver(Action<IServiceCollection> configureServices) : IObserver<DiagnosticListener>, IObserver<KeyValuePair<string, object?>>
{
    private readonly TaskCompletionSource<IHost> _host = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public Task<IHost> Host
        => _host.Task;

    public void OnNext(DiagnosticListener value)
    {
        ArgumentNullException.ThrowIfNull(value);

        if (string.Equals(value.Name, "Microsoft.Extensions.Hosting", StringComparison.Ordinal))
            value.Subscribe(this);
    }

    public void OnNext(KeyValuePair<string, object?> value)
    {
        if (string.Equals(value.Key, "HostBuilding", StringComparison.Ordinal) && value.Value is IHostBuilder builder)
            builder.ConfigureServices((_, services) => configureServices(services));

        if (string.Equals(value.Key, "HostBuilt", StringComparison.Ordinal) && value.Value is IHost host)
            _host.TrySetResult(host);
    }

    public void OnCompleted()
    {
        // The listener of the host ends before the host runs, and nothing waits for that.
    }

    public void OnError(Exception error)
        => _host.TrySetException(error);
}
