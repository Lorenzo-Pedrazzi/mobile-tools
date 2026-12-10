using System.Windows.Input;

namespace MobileTools.App.ViewModels;

public sealed class AsyncCommand : ICommand
{
    private readonly Func<Task> _execute;
    private bool _isExecuting;

    public AsyncCommand(Func<Task> execute)
    {
        ArgumentNullException.ThrowIfNull(execute);
        _execute = execute;
    }

    public event EventHandler? CanExecuteChanged;

    public bool CanExecute(object? parameter) => !_isExecuting;

    public async void Execute(object? parameter) => await ExecuteAsync();

    public async Task ExecuteAsync()
    {
        if (_isExecuting)
        {
            return;
        }

        SetExecuting(true);
        try
        {
            await _execute();
        }
        finally
        {
            SetExecuting(false);
        }
    }

    private void SetExecuting(bool value)
    {
        _isExecuting = value;
        CanExecuteChanged?.Invoke(this, EventArgs.Empty);
    }
}
