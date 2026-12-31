# Analysers of the C# code

These notes cover `Meziantou.Analyzer`, `Microsoft.CodeAnalysis.BannedApiAnalyzers`, `Roslynator.*` and `SonarAnalyzer.CSharp`.
The rules for analysers and suppressions are in the [handbook](../../../../docs/000-handbook/120-csharp-json-aot-and-analysers.md).

## A new finding

- A minor release may add a rule or change a default severity, and with warnings as errors the build then fails.
  That is expected and no regression: fix the code, or switch the rule off in [.editorconfig](../../../../.editorconfig) with the reason.
- A release that needs a change of the configuration also changes what the next review has to read, so name the rule in the report.

## Suppressions that a release made unnecessary

1. Replace every suppression (`SuppressMessage`, `#pragma warning disable` and the `NoWarn` lists) with a blank line, so that the line numbers stay.
2. Build every configuration with `-p:TreatWarningsAsErrors=false`.
3. Match the findings with the list.
   An attribute covers the nearest finding of its rule below it, a pragma the lines up to its `restore`, and an entry of `NoWarn` its project.
4. Delete the suppressions whose rule no longer reports, in a pull request of their own, and restore the rest.
   A build shows warnings only, so it proves nothing about a rule with the severity `suggestion`.
5. Delete each `using System.Diagnostics.CodeAnalysis;` that has no use any more.

## Two rules for one problem

- One problem is reported by one rule, and `.editorconfig` switches the other one off with a comment that names the rule that stays.
- Keep the rule that catches more cases.
  Try the pair on edge cases in a file that you throw away, such as a cancellation token from a field, `x || true`, `lock` on a string, `Any(predicate)` on a `List<T>` and `if (a) ;`.
- Compare each new rule of a release with the rules that are on already.

| Rules | Result | Checked |
|---|---|---|
| MA0246, MA0247 and MA0248, which report nullable attributes that the compiler ignores | No other rule reports them, so all three stay on | 2026-12-20, Meziantou 3.0.351 |
| MA0036, RCS1102, CA1052 and S1118, which ask for a static class | None covers the others: only MA0036 reports an empty class, only CA1052 one with a private constructor, only S1118 one with a protected static member | 2026-12-20, Meziantou 3.0.358 |
| S2325 and CA1822, which ask for a static member | CA1822 stays on, because it leaves event handlers alone | 2026-11-29 |

## BannedApiAnalyzers

<!-- conventions-check: allow link-first-mention - The file can be missing -->
- The package reads `BannedSymbols.txt` and every file named `BannedSymbols.*.txt`, and without it the lists have no effect.
  After an update, check that a banned member still gives RS0030.
