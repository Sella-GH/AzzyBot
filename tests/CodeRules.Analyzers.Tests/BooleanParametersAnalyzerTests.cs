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
    [InlineData("public class Log { public void {|RUL0025:Set|}(bool on, bool loud) { } }")]
    [InlineData("public class Log { internal static void {|RUL0025:Set|}(int id, bool on, string name, bool loud) { } }")]
    [InlineData("public class Log { protected void {|RUL0025:Set|}(bool? on, bool loud) { } }")]
    [InlineData("public class Log { protected internal void {|RUL0025:Set|}(bool on = false, bool? loud = null) { } }")]
    [InlineData("public static class Log { public static void {|RUL0025:Set|}(this bool on, bool loud) { } }")]
    [InlineData("public static class Log { extension(int count) { public void {|RUL0025:Set|}(bool on, bool loud) { } } }")]
    [InlineData("public interface ILog { void {|RUL0025:Set|}(bool on, bool loud); }")]
    [InlineData("public class Log { public virtual void {|RUL0025:Set|}(bool on, bool loud) { } } public class File : Log { public override void Set(bool on, bool loud) { } }")]
    [InlineData("public partial class Log { public partial void {|RUL0025:Set|}(bool on, bool loud); public partial void Set(bool on, bool loud) { } }")]
    public async Task ReportsAMethodThatOtherTypesSeeAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public bool On { get; } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public static bool On { get; } public static bool Loud { get; } }")]
    [InlineData("public class Log { public {|RUL0025:Log|}(bool on, bool loud) { } public bool IsOn { get; } public bool IsLoud { get; } }")]
    [InlineData("public class {|RUL0025:Log|}(bool on, bool loud) { public bool Both => on && loud; }")]
    [InlineData("public record class Log(int Id) { public {|RUL0025:Log|}(bool on, bool loud) : this(0) { } }")]
    public async Task ReportsAConstructorThatDoesNotOnlyFillPropertiesAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public void Set(bool on, int id) { } }")]
    [InlineData("public class Log { public void Set(bool on, ref bool loud, out bool quiet, in bool mute) { quiet = loud; } }")]
    [InlineData("public class Log { public void Set(bool[] states, params bool[] more) { } }")]
    [InlineData("public class Log { private void Set(bool on, bool loud) { } }")]
    [InlineData("public class Log { private protected void Set(bool on, bool loud) { } }")]
    [InlineData("public class Log { private class File { public void Set(bool on, bool loud) { } } }")]
    public async Task DoesNotReportOneBoolOrAMethodThatNoOtherTypeSeesAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Base { protected virtual void {|RUL0025:Set|}(bool on, bool loud) { } } public class Log : Base { protected sealed override void Set(bool on, bool loud) { } }")]
    [InlineData("public interface ILog { void {|RUL0025:Set|}(bool on, bool loud); } public class Log : ILog { public void Set(bool on, bool loud) { } }")]
    [InlineData("public interface ILog { void {|RUL0025:Set|}(bool on, bool loud); } public class Log : ILog { void ILog.Set(bool on, bool loud) { } }")]
    public async Task ReportsOnlyTheDeclarationThatDictatesASignatureAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public static class Log { extension(bool) { public static bool operator +(bool left, bool right) => left || right; } }")]
    [InlineData("""public static class Log { [DllImport("native")] public static extern void Set(bool on, bool loud); }""")]
    [InlineData("""public static partial class Log { [LibraryImport("native")] internal static partial void Set([MarshalAs(UnmanagedType.I1)] bool on, [MarshalAs(UnmanagedType.I1)] bool loud); internal static partial void Set(bool on, bool loud) { } }""")]
    [InlineData("public class Log { public void Run() { void Set(bool on, bool loud) { } Set(true, false); } }")]
    [InlineData("public class Log { public void Run() { Action<bool, bool> set = static (bool on, bool loud) => { }; set(true, false); } }")]
    public async Task DoesNotReportAnOperatorANativeMethodOrAFunctionInsideAMethodAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class Log { public Log(bool on, bool loud) { } public bool On { get; } public bool Loud { get; } }")]
    [InlineData("public class Log { public Log(bool isOn, bool isLoud, int id) { } public bool IsOn { get; } public bool IsLoud { get; } }")]
    [InlineData("public class Log(bool on, bool loud) { public bool On { get; } = on; public bool Loud { get; } = loud; }")]
    [InlineData("public record class Log(bool On, bool Loud);")]
    [InlineData("public readonly record struct Log(bool On, bool Loud);")]
    [InlineData("public record class Switch(bool On, bool Loud); public record class Log(bool On, bool Loud) : Switch(On, Loud);")]
    public async Task DoesNotReportAConstructorThatOnlyFillsPropertiesAsync(string source)
        => await RunAsync(source);

    [Fact]
    public async Task DoesNotReportInATestProjectAsync()
        => await RunAsync("public class Log { public void Set(bool on, bool loud) { } }", isTestProject: true);
}
