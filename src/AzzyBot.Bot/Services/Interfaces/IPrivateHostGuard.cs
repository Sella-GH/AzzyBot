using System.IO;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.Services.Interfaces;

public interface IPrivateHostGuard
{
    ValueTask<Stream> ConnectAsync(SocketsHttpConnectionContext context, CancellationToken cancellationToken);
    Task<IPAddress[]> ResolveAsync(string host, bool reportsRefusal = true, CancellationToken cancellationToken = default);
}
