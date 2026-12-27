using Xunit;

namespace AzzyBot.Core.Tests.Services.General;

/// <summary>
/// The tests that change the stored key of the whole process, which run alone.
/// </summary>
[CollectionDefinition(nameof(CryptoStoredKeyGroup), DisableParallelization = true)]
public sealed class CryptoStoredKeyGroup;
