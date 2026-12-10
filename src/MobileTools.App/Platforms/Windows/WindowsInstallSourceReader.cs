using MobileTools.Core;

namespace MobileTools.App.Services;

public sealed class WindowsInstallSourceReader : IInstallSourceReader
{
    public InstallSourceResult Read() => new(InstallChannel.WindowsLocal, null, null);
}
