using Android.Content.PM;
using MobileTools.Core;

namespace MobileTools.App.Services;

public sealed class AndroidInstallSourceReader : IInstallSourceReader
{
    public InstallSourceResult Read()
    {
        var context = global::Android.App.Application.Context;
        var packageManager = context.PackageManager;
        var packageName = context.PackageName;
        if (packageManager is null || string.IsNullOrEmpty(packageName))
        {
            return new InstallSourceResult(InstallChannel.Unknown, null, null);
        }

        string? installingPackageName;
        string? initiatingPackageName = null;
        try
        {
            if (OperatingSystem.IsAndroidVersionAtLeast(30))
            {
                var sourceInfo = packageManager.GetInstallSourceInfo(packageName);
                installingPackageName = sourceInfo.InstallingPackageName;
                initiatingPackageName = sourceInfo.InitiatingPackageName;
            }
            else
            {
                installingPackageName = ReadLegacyInstallerPackageName(packageManager, packageName);
            }
        }
        catch (Exception)
        {
            return new InstallSourceResult(InstallChannel.Unknown, null, null);
        }

        var channel = AndroidInstallSourceClassifier.Classify(installingPackageName, initiatingPackageName);
        var installer = !string.IsNullOrWhiteSpace(installingPackageName)
            ? installingPackageName.Trim()
            : string.IsNullOrWhiteSpace(initiatingPackageName) ? null : initiatingPackageName.Trim();

        return new InstallSourceResult(channel, installer, null);
    }

#pragma warning disable CA1422, CS0618
    private static string? ReadLegacyInstallerPackageName(PackageManager packageManager, string packageName)
        => packageManager.GetInstallerPackageName(packageName);
#pragma warning restore CA1422, CS0618
}
