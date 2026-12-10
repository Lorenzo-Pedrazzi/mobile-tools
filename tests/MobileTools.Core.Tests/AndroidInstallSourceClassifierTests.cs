namespace MobileTools.Core.Tests;

public sealed class AndroidInstallSourceClassifierTests
{
    private static readonly InstallChannel[] AndroidChannels =
    [
        InstallChannel.Unknown,
        InstallChannel.GooglePlay,
        InstallChannel.AmazonAppstore,
        InstallChannel.SamsungGalaxyStore,
        InstallChannel.HuaweiAppGallery,
        InstallChannel.OtherStore,
        InstallChannel.PackageInstaller,
        InstallChannel.AdbShell,
    ];

    [Theory]
    [InlineData("com.android.vending", null, InstallChannel.GooglePlay)]
    [InlineData("com.android.vending", "com.android.vending", InstallChannel.GooglePlay)]
    [InlineData("com.amazon.venezia", null, InstallChannel.AmazonAppstore)]
    [InlineData("com.amazon.venezia", "com.amazon.venezia", InstallChannel.AmazonAppstore)]
    [InlineData("com.sec.android.app.samsungapps", null, InstallChannel.SamsungGalaxyStore)]
    [InlineData("com.sec.android.app.samsungapps", "com.sec.android.app.samsungapps", InstallChannel.SamsungGalaxyStore)]
    [InlineData("com.huawei.appmarket", null, InstallChannel.HuaweiAppGallery)]
    [InlineData("com.huawei.appmarket", "com.huawei.appmarket", InstallChannel.HuaweiAppGallery)]
    [InlineData("com.google.android.packageinstaller", null, InstallChannel.PackageInstaller)]
    [InlineData("com.google.android.packageinstaller", "com.google.android.documentsui", InstallChannel.PackageInstaller)]
    [InlineData("com.android.packageinstaller", null, InstallChannel.PackageInstaller)]
    [InlineData("com.android.packageinstaller", "com.android.chrome", InstallChannel.PackageInstaller)]
    [InlineData("com.example.mdm.agent", null, InstallChannel.OtherStore)]
    [InlineData("org.fdroid.fdroid", "org.fdroid.fdroid", InstallChannel.OtherStore)]
    public void Classify_KnownInstallingPackage_ReturnsExpectedChannel(string? installing, string? initiating, InstallChannel expected)
    {
        Assert.Equal(expected, AndroidInstallSourceClassifier.Classify(installing, initiating));
    }

    [Theory]
    [InlineData("com.android.shell", null)]
    [InlineData("com.android.shell", "com.android.shell")]
    [InlineData(null, "com.android.shell")]
    [InlineData("", "com.android.shell")]
    [InlineData("com.android.vending", "com.android.shell")]
    [InlineData("com.google.android.packageinstaller", "com.android.shell")]
    [InlineData("com.example.mdm.agent", "com.android.shell")]
    [InlineData("com.android.shell", "com.android.vending")]
    public void Classify_ShellAsInstallingOrInitiating_ReturnsAdbShell(string? installing, string? initiating)
    {
        Assert.Equal(InstallChannel.AdbShell, AndroidInstallSourceClassifier.Classify(installing, initiating));
    }

    [Theory]
    [InlineData(null, null)]
    [InlineData("", "")]
    [InlineData(null, "")]
    [InlineData("", null)]
    [InlineData("   ", "\t")]
    [InlineData(" \r\n ", null)]
    public void Classify_InstallingAndInitiatingMissing_ReturnsUnknown(string? installing, string? initiating)
    {
        Assert.Equal(InstallChannel.Unknown, AndroidInstallSourceClassifier.Classify(installing, initiating));
    }

    [Theory]
    [InlineData(null, "com.google.android.documentsui")]
    [InlineData("", "com.android.chrome")]
    [InlineData("   ", "com.example.filemanager")]
    [InlineData(null, "com.android.vending")]
    public void Classify_InstallingMissingAndInitiatingPresent_ReturnsPackageInstaller(string? installing, string? initiating)
    {
        Assert.Equal(InstallChannel.PackageInstaller, AndroidInstallSourceClassifier.Classify(installing, initiating));
    }

    [Theory]
    [InlineData("COM.ANDROID.VENDING", null, InstallChannel.GooglePlay)]
    [InlineData("  com.android.vending  ", null, InstallChannel.GooglePlay)]
    [InlineData("Com.Android. Vending", null, InstallChannel.GooglePlay)]
    [InlineData("Com.Amazon.Venezia", null, InstallChannel.AmazonAppstore)]
    [InlineData(" com.sec.android.app.SamsungApps ", null, InstallChannel.SamsungGalaxyStore)]
    [InlineData("com.huawei. appmarket", null, InstallChannel.HuaweiAppGallery)]
    [InlineData("Com.Google.Android.PackageInstaller", null, InstallChannel.PackageInstaller)]
    [InlineData("\tCOM.ANDROID.PACKAGEINSTALLER\n", null, InstallChannel.PackageInstaller)]
    [InlineData("COM.ANDROID.SHELL", null, InstallChannel.AdbShell)]
    [InlineData(null, " Com.Android.Shell ", InstallChannel.AdbShell)]
    [InlineData("com.android .shell", null, InstallChannel.AdbShell)]
    [InlineData(" Com.Example.Store ", null, InstallChannel.OtherStore)]
    public void Classify_IgnoresCaseAndWhitespace(string? installing, string? initiating, InstallChannel expected)
    {
        Assert.Equal(expected, AndroidInstallSourceClassifier.Classify(installing, initiating));
    }

    [Fact]
    public void Classify_AnyCombination_ReturnsOnlyAndroidChannels()
    {
        string?[] packages =
        [
            null,
            "",
            "   ",
            "com.android.vending",
            "com.amazon.venezia",
            "com.sec.android.app.samsungapps",
            "com.huawei.appmarket",
            "com.google.android.packageinstaller",
            "com.android.packageinstaller",
            "com.android.shell",
            "com.example.mdm.agent",
            "COM.ANDROID.VENDING",
        ];

        foreach (var installing in packages)
        {
            foreach (var initiating in packages)
            {
                var channel = AndroidInstallSourceClassifier.Classify(installing, initiating);
                Assert.Contains(channel, AndroidChannels);
            }
        }
    }
}
