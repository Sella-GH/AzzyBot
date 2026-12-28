using System;
using System.Threading.Tasks;

using DSharpPlus.Commands.Converters;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Converters.General;

internal sealed class UriArgumentConverter : ISlashArgumentConverter<Uri>
{
    public DiscordApplicationCommandOptionType ParameterType
        => DiscordApplicationCommandOptionType.String;

    public string ReadableName
        => "Url";

    public Task<Optional<Uri>> ConvertAsync(ConverterContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        string value = $"{context.Argument}".Trim();
        if (value.Length is 0)
            return Task.FromResult(Optional.FromNoValue<Uri>());

        if (!StartsWithScheme(value))
            value = $"https://{value}";

        Optional<Uri> result = (Uri.TryCreate(value, UriKind.Absolute, out Uri? uri) && (string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.Ordinal) || string.Equals(uri.Scheme, Uri.UriSchemeHttp, StringComparison.Ordinal)))
            ? Optional.FromValue(uri)
            : Optional.FromNoValue<Uri>();

        return Task.FromResult(result);
    }

    private static bool StartsWithScheme(string value)
    {
        int colon = value.IndexOf(':', StringComparison.Ordinal);
        if (colon is < 1 || !Uri.CheckSchemeName(value[..colon]))
            return false;

        // "localhost:8080" and "example.com:8000" are a host and a port, although the name before the colon could also be a scheme.
        ReadOnlySpan<char> rest = value.AsSpan(colon + 1);
        int end = rest.IndexOfAny('/', '?', '#');
        ReadOnlySpan<char> port = (end is -1) ? rest : rest[..end];

        return port.IsEmpty || port.ContainsAnyExceptInRange('0', '9');
    }
}
