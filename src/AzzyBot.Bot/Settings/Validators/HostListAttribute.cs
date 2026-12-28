using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Linq;

namespace AzzyBot.Bot.Settings.Validators;

/// <summary>
/// Accepts a list in which every entry is one host name or one IP address.
/// </summary>
[AttributeUsage(AttributeTargets.Property)]
internal sealed class HostListAttribute : ValidationAttribute
{
    protected override ValidationResult? IsValid(object? value, ValidationContext validationContext)
    {
        ArgumentNullException.ThrowIfNull(validationContext);

        if (value is not IEnumerable<string> hosts)
            return ValidationResult.Success;

        string[] wrong = [.. hosts.Where(static h => string.IsNullOrEmpty(h) || Uri.CheckHostName(h.TrimEnd('.')) is UriHostNameType.Unknown)];

        return (wrong.Length is 0)
            ? ValidationResult.Success
            : new($"{validationContext.DisplayName} can only contain host names and IP addresses like azuracast.lan or 192.168.1.10, without a scheme, a port, a path or a range. Wrong: {string.Join(", ", wrong.Select(static h => $"\"{h}\""))}");
    }
}
