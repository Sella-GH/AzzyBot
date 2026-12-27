using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;

using AzzyBot.Bot.Models.AzuraCast;

namespace AzzyBot.Bot.Services.AzuraCast;

[SuppressMessage("Roslynator", "RCS1241:Implement non-generic counterpart", Justification = "Not needed")]
public sealed class AzuraFileComparer : IEqualityComparer<AzuraFilesModel>
{
    [SuppressMessage("Style", "IDE0046:Convert to conditional expression", Justification = "Code style")]
    public bool Equals(AzuraFilesModel? x, AzuraFilesModel? y)
    {
        if (ReferenceEquals(x, y))
            return true;

        if (x is null || y is null)
            return false;

        return string.Equals(x.UniqueId, y.UniqueId, StringComparison.OrdinalIgnoreCase) && string.Equals(x.SongId, y.SongId, StringComparison.OrdinalIgnoreCase);
    }

    public int GetHashCode(AzuraFilesModel? obj)
    {
        if (obj is null)
            return 0;

        unchecked
        {
            int hash = 17;

            hash = (hash * 23) + (obj.UniqueId?.GetHashCode(StringComparison.OrdinalIgnoreCase) ?? 0);
            hash = (hash * 23) + (obj.SongId?.GetHashCode(StringComparison.OrdinalIgnoreCase) ?? 0);

            return hash;
        }
    }
}
