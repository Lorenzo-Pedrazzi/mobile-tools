namespace MobileTools.Core;

public static class AppleInstallSourceClassifier
{
    private const string SandboxReceiptFileName = "sandboxReceipt";

    public static InstallChannel Classify(bool isSimulator, string? receiptFileName, ProvisioningProfile? profile)
    {
        if (isSimulator)
        {
            return InstallChannel.Simulator;
        }

        return profile switch
        {
            { ProvisionsAllDevices: true } => InstallChannel.Enterprise,
            { GetTaskAllow: true } => InstallChannel.Development,
            { ProvisionedDeviceCount: > 0 } => InstallChannel.AdHoc,
            not null => InstallChannel.Unknown,
            null => IsSandboxReceipt(receiptFileName) ? InstallChannel.TestFlight : InstallChannel.AppStore,
        };
    }

    private static bool IsSandboxReceipt(string? receiptFileName)
        => string.Equals(receiptFileName?.Trim(), SandboxReceiptFileName, StringComparison.OrdinalIgnoreCase);
}
