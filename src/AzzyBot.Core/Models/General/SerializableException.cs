using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Text.Json.Serialization;

namespace AzzyBot.Core.Models.General;

/// <summary>
/// Represents a serializable exception record.
/// </summary>
[SuppressMessage("Naming", "CA1711:Identifiers should not have incorrect suffix", Justification = "It is the data of an exception for a file, and no exception that code throws.")]
public sealed record class SerializableException
{
    /// <summary>
    /// The source of the exception.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? Source { get; init; }

    /// <summary>
    /// The type of the exception.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? Type { get; init; }

    /// <summary>
    /// The message of the exception.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? Message { get; init; }

    /// <summary>
    /// The stack trace of the exception.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public IReadOnlyList<string>? StackTrace { get; init; }

    /// <summary>
    /// The inner exception of the exception.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public SerializableException? InnerException { get; init; }

    public SerializableException(Exception exception)
    {
        ArgumentNullException.ThrowIfNull(exception);

        Source = exception.Source;
        Type = exception.GetType().ToString();
        Message = exception.Message;
        StackTrace = exception.StackTrace?.Split(Environment.NewLine).Select(static s => s.TrimStart()).ToList();
        InnerException = (exception.InnerException is not null)
            ? new SerializableException(exception.InnerException)
            : null;
    }
}
