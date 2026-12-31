using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class RegionAnalyzerTests
{
    [Fact]
    public async Task ReportsEachRegionAlsoInCodeThatAnIfLeavesOutAsync()
        => await AnalyzerRunner.VerifyAsync<RegionAnalyzer>("""
            {|RUL0028:#region Types|}
            public sealed class Sample
            {
                {|RUL0028:#region|}
                public int Number { get; }
                #endregion

            #if NEVER
                {|RUL0028:#region Left out|}
                #endregion
            #endif
            }
            #endregion Types
            """);
}
