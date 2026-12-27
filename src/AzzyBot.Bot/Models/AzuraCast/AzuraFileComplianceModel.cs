namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents custom compliance data for a media file from AzuraCast.
/// </summary>
public sealed record class AzuraFileComplianceModel
{
    /// <summary>
    /// Whether the media file is compliant.
    /// </summary>
    public bool IsCompliant { get; init; }

    /// <summary>
    /// Whether the media file's title is compliant.
    /// </summary>
    public bool TitleCompliance { get; init; }

    /// <summary>
    /// Whether the media file's performer is compliant.
    /// </summary>
    public bool PerformerCompliance { get; init; }

    public AzuraFileComplianceModel(bool isCompliant, bool titleCompliance, bool performerCompliance)
    {
        IsCompliant = isCompliant;
        TitleCompliance = titleCompliance;
        PerformerCompliance = performerCompliance;
    }
}
