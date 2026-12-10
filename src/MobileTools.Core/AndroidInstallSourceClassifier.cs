using System.Text;

namespace MobileTools.Core;

public static class AndroidInstallSourceClassifier
{
    private const string GooglePlayPackage = "com.android.vending";
    private const string AmazonAppstorePackage = "com.amazon.venezia";
    private const string SamsungGalaxyStorePackage = "com.sec.android.app.samsungapps";
    private const string HuaweiAppGalleryPackage = "com.huawei.appmarket";
    private const string GooglePackageInstallerPackage = "com.google.android.packageinstaller";
    private const string AndroidPackageInstallerPackage = "com.android.packageinstaller";
    private const string ShellPackage = "com.android.shell";

    public static InstallChannel Classify(string? installingPackageName, string? initiatingPackageName)
    {
        var installing = Normalize(installingPackageName);
        var initiating = Normalize(initiatingPackageName);

        if (installing == ShellPackage || initiating == ShellPackage)
        {
            return InstallChannel.AdbShell;
        }

        if (installing.Length == 0)
        {
            return initiating.Length == 0 ? InstallChannel.Unknown : InstallChannel.PackageInstaller;
        }

        return installing switch
        {
            GooglePlayPackage => InstallChannel.GooglePlay,
            AmazonAppstorePackage => InstallChannel.AmazonAppstore,
            SamsungGalaxyStorePackage => InstallChannel.SamsungGalaxyStore,
            HuaweiAppGalleryPackage => InstallChannel.HuaweiAppGallery,
            GooglePackageInstallerPackage or AndroidPackageInstallerPackage => InstallChannel.PackageInstaller,
            _ => InstallChannel.OtherStore,
        };
    }

    private static string Normalize(string? packageName)
    {
        if (string.IsNullOrEmpty(packageName))
        {
            return string.Empty;
        }

        var builder = new StringBuilder(packageName.Length);
        foreach (var character in packageName)
        {
            if (!char.IsWhiteSpace(character))
            {
                builder.Append(char.ToLowerInvariant(character));
            }
        }

        return builder.ToString();
    }
}
