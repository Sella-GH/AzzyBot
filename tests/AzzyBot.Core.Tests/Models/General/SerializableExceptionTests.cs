using System;

using AzzyBot.Core.Models.General;

using Xunit;

namespace AzzyBot.Core.Tests.Models.General;

public sealed class SerializableExceptionTests
{
    private static InvalidOperationException Thrown()
    {
        try
        {
            throw new InvalidOperationException("outer", new ArgumentException("inner"));
        }
        catch (InvalidOperationException exception)
        {
            return exception;
        }
    }

    [Fact]
    public void AThrownExceptionKeepsItsTypeMessageTraceAndInnerException()
    {
        SerializableException result = new(Thrown());

        Assert.Equal(typeof(InvalidOperationException).ToString(), result.Type);
        Assert.Equal("outer", result.Message);
        Assert.NotEmpty(result.StackTrace!);
        Assert.All(result.StackTrace!, static line => Assert.False(line.StartsWith(' ', StringComparison.Ordinal)));
        Assert.Equal("inner", result.InnerException?.Message);
        Assert.Equal(typeof(ArgumentException).ToString(), result.InnerException?.Type);
    }

    [Fact]
    public void AnExceptionThatWasNeverThrownHasNoTraceAndNoInnerException()
    {
        SerializableException result = new(new InvalidOperationException("never thrown"));

        Assert.Null(result.StackTrace);
        Assert.Null(result.InnerException);
    }
}
