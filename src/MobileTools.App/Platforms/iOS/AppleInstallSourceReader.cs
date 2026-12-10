using Foundation;
using MobileTools.Core;

namespace MobileTools.App.Services;

public sealed class AppleInstallSourceReader : IInstallSourceReader
{
    private readonly IDeviceInfo _deviceInfo;

    public AppleInstallSourceReader(IDeviceInfo deviceInfo)
    {
        ArgumentNullException.ThrowIfNull(deviceInfo);
        _deviceInfo = deviceInfo;
    }

    public InstallSourceResult Read()
    {
        var isSimulator = _deviceInfo.DeviceType == DeviceType.Virtual;
        var receiptFileName = ReadReceiptFileName();
        var profile = ReadEmbeddedProfile();
        var channel = AppleInstallSourceClassifier.Classify(isSimulator, receiptFileName, profile);
        return new InstallSourceResult(channel, null, profile);
    }

    private static string? ReadReceiptFileName()
    {
        try
        {
#pragma warning disable CA1422, CS0618
            return NSBundle.MainBundle.AppStoreReceiptUrl?.LastPathComponent;
#pragma warning restore CA1422, CS0618
        }
        catch (Exception)
        {
            return null;
        }
    }

    private static ProvisioningProfile? ReadEmbeddedProfile()
    {
        try
        {
            var path = NSBundle.MainBundle.PathForResource("embedded", "mobileprovision");
            if (string.IsNullOrEmpty(path) || !File.Exists(path))
            {
                return null;
            }

            return ProvisioningProfileReader.TryRead(File.ReadAllBytes(path));
        }
        catch (Exception)
        {
            return null;
        }
    }
}
