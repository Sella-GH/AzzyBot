using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class BooleanParametersAnalyzerTests
{
    private static async Task RunAsync(string types, bool isTestProject = false)
    {
        string source = $$"""
            using System;
            using System.Runtime.InteropServices;

            {{types}}
            """;

        await AnalyzerRunner.VerifyAsync<BooleanParametersAnalyzer>(source, isTestProject);
    }

    [Theory]
    [InlineData("public class Log { internal static void {|RUL0025:Set|}(int id, bool on, string name, bool loud) { } }")]
    [InlineData("public class Log { protected void {|RUL0025:Set|}(bool? on, bool loud) { } }")]
    [InlineData("public class Log { public virtual void {|RUL0025:Set|}(bool on, bool loud) { } } public class File : Log { public override void Set(bool on, bool loud) { } }")]
    [InlineData("public partial class Log { public partial void {|RUL0025:Set|}(bool on, bool loud); public partial void Set(bool on, bool loud) { } }")]
    [InlineData("public class Log { [Obsolete] public void {|RUL0025:Set|}(bool on, bool loud) { } }")]
    [InlineData("public class Log { public void {|RUL0025:Set|}(bool isOn, bool isLoud) { } public bool IsOn { get; } public bool IsLoud { get; } }")]
    public async Task ReportsAMethodThatOtherTypesSeeAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public bool On { get; } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public static bool On { get; } public static bool Loud { get; } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public bool IsOn { get; } public bool IsLoud { get; } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public readonly bool On; public readonly bool Loud; }")]
    public async Task ReportsAConstructorThatDoesNotOnlyFillPropertiesAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public void Set(bool on, ref bool loud, out bool quiet, in bool mute) { quiet = loud; } }")]
    [InlineData("public class Log { private void Set(bool on, bool loud) { } }")]
    public async Task DoesNotReportOneBoolOrAMethodThatNoOtherTypeSeesAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public static class Log { extension(bool) { public static bool operator +(bool left, bool right) => left || right; } }")]
    [InlineData("""public static class Log { [DllImport("native")] public static extern void Set(bool on, bool loud); }""")]
    [InlineData("""public static partial class Log { [LibraryImport("native")] internal static partial void Set([MarshalAs(UnmanagedType.I1)] bool on, [MarshalAs(UnmanagedType.I1)] bool loud); internal static partial void Set(bool on, bool loud) { } }""")]
    public async Task DoesNotReportAnOperatorANativeMethodOrAFunctionInsideAMethodAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public Log(bool isOn, bool isLoud, int id) { } public bool IsOn { get; } public bool IsLoud { get; } }")]
    [InlineData("public record class Switch(bool On, bool Loud); public record class Log(bool On, bool Loud) : Switch(On, Loud);")]
    public async Task DoesNotReportAConstructorThatOnlyFillsPropertiesAsync(string source)
        => await RunAsync(source);

    [Fact]
    public async Task DoesNotReportInATestProjectAsync()
        => await RunAsync("public class Log { public void Set(bool on, bool loud) { } }", isTestProject: true);
}
