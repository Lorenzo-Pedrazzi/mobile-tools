using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using MobileTools.App.Services;
using MobileTools.App.ViewModels;

namespace MobileTools.App;

public static class MauiProgram
{
    public static MauiApp CreateMauiApp()
    {
        var builder = MauiApp.CreateBuilder();
        builder.UseMauiApp<App>();

        builder.Services.AddSingleton(AppInfo.Current);
        builder.Services.AddSingleton(DeviceInfo.Current);
        builder.Services.AddSingleton(Clipboard.Default);
        builder.Services.AddSingleton(Share.Default);

#if ANDROID
        builder.Services.AddSingleton<IInstallSourceReader, AndroidInstallSourceReader>();
#elif IOS
        builder.Services.AddSingleton<IInstallSourceReader, AppleInstallSourceReader>();
#elif WINDOWS
        builder.Services.AddSingleton<IInstallSourceReader, WindowsInstallSourceReader>();
#else
        builder.Services.AddSingleton<IInstallSourceReader, UnsupportedPlatformInstallSourceReader>();
#endif

        builder.Services.AddSingleton<MainViewModel>();
        builder.Services.AddSingleton<MainPage>();

#if DEBUG
        builder.Logging.AddDebug();
#endif

        return builder.Build();
    }
}
