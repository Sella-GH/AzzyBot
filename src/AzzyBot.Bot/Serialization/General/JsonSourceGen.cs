using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Text.Json.Serialization;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Models.General;

namespace AzzyBot.Bot.Serialization.General;

[SuppressMessage("Roslynator", "RCS1251:Remove unnecessary braces from record declaration", Justification = "Class has to be empty.")]
[JsonSourceGenerationOptions
(
    GenerationMode = JsonSourceGenerationMode.Default,
    WriteIndented = true,
    RespectNullableAnnotations = true,
    RespectRequiredConstructorParameters = true
)]
// Serialisation.
[JsonSerializable(typeof(AppSettingsModel))]
[JsonSerializable(typeof(AzuraAdminStationConfig))]
[JsonSerializable(typeof(AzuraFileUpload))]
[JsonSerializable(typeof(IEnumerable<AzuraFile>))]
[JsonSerializable(typeof(AzuraInternalRequest))]
[JsonSerializable(typeof(SerializableException))]
// Deserialisation.
[JsonSerializable(typeof(AzuraAdminStationConfig))]
[JsonSerializable(typeof(IEnumerable<AzuraAdminStationConfig>))]
[JsonSerializable(typeof(AzuraError))]
[JsonSerializable(typeof(AzuraFile))]
[JsonSerializable(typeof(AzuraFileDetails))]
[JsonSerializable(typeof(IEnumerable<AzuraFileDetails>))]
[JsonSerializable(typeof(AzuraHardwareStats))]
[JsonSerializable(typeof(AzuraHlsMount))]
[JsonSerializable(typeof(IEnumerable<AzuraHlsMount>))]
[JsonSerializable(typeof(AzuraNowPlayingData))]
[JsonSerializable(typeof(AzuraPlaylist))]
[JsonSerializable(typeof(IEnumerable<AzuraPlaylist>))]
[JsonSerializable(typeof(AzuraRequest))]
[JsonSerializable(typeof(IEnumerable<AzuraRequest>))]
[JsonSerializable(typeof(AzuraRequestQueueItem))]
[JsonSerializable(typeof(IEnumerable<AzuraRequestQueueItem>))]
[JsonSerializable(typeof(IEnumerable<AzuraMediaItem>))]
[JsonSerializable(typeof(AzuraSongData))]
[JsonSerializable(typeof(AzuraStationHistoryItem))]
[JsonSerializable(typeof(IEnumerable<AzuraStationHistoryItem>))]
[JsonSerializable(typeof(AzuraStationListener))]
[JsonSerializable(typeof(IEnumerable<AzuraStationListener>))]
[JsonSerializable(typeof(AzuraStationQueueItemDetailed))]
[JsonSerializable(typeof(IEnumerable<AzuraStationQueueItemDetailed>))]
[JsonSerializable(typeof(AzuraStation))]
[JsonSerializable(typeof(AzuraStationStatus))]
[JsonSerializable(typeof(AzuraStatus))]
[JsonSerializable(typeof(AzuraSystemLogs))]
[JsonSerializable(typeof(AzuraSystemLog))]
[JsonSerializable(typeof(IEnumerable<AzuraSystemLogEntry>))]
[JsonSerializable(typeof(AzuraUpdate))]
[JsonSerializable(typeof(AzuraUpdateError))]
[JsonSerializable(typeof(List<AzzyUpdate>))]
[SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "This is the list of every type that is written as or read from JSON (2026-12-28).")]
internal sealed partial class JsonSourceGen : JsonSerializerContext;
