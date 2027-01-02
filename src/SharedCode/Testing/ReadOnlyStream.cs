#nullable enable

using System;
using System.IO;

namespace SharedCode.Testing;

/// <summary>
/// A stream that can only be read, does not seek and reports no length, like a stream from a network or a pipe.
/// </summary>
internal abstract class ReadOnlyStream : Stream
{
    public override bool CanRead
        => true;

    public override bool CanSeek
        => false;

    public override bool CanWrite
        => false;

    public override long Length
        => throw new NotSupportedException();

    public override long Position
    {
        get => throw new NotSupportedException();
        set => throw new NotSupportedException();
    }

    public override void Flush()
    {
        // Nothing is written, so there is nothing to flush.
    }

    public override long Seek(long offset, SeekOrigin origin)
        => throw new NotSupportedException();

    public override void SetLength(long value)
        => throw new NotSupportedException();

    public override void Write(byte[] buffer, int offset, int count)
        => throw new NotSupportedException();
}
