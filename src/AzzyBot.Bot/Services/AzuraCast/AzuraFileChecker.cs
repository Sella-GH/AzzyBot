using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;

using TagLibSharp2.Core;

namespace AzzyBot.Bot.Services.AzuraCast;

internal static class AzuraFileChecker
{
    public static async Task<AzuraFileCompliance> FileIsCompliantAsync(string path, CancellationToken cancellationToken = default)
    {
        MediaFileResult media = await MediaFile.ReadAsync(path, cancellationToken: cancellationToken);

        bool titleCompliant = !string.IsNullOrWhiteSpace(media.Tag?.Title);
        bool artistCompliant = !string.IsNullOrWhiteSpace(media.Tag?.Artist);
        bool isCompliant = titleCompliant && artistCompliant;

        return new AzuraFileCompliance(isCompliant, titleCompliant, artistCompliant);
    }
}
