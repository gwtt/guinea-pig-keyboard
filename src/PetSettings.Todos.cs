using System;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;

namespace WheekKeys
{
    internal sealed partial class PetSettings
    {
        private Expander publicSignEditor;
        private readonly TextBox todoInput = new TextBox();
        private readonly TextBlock currentTodo = Label(13, Ink), todoError = Label(12, Danger);
        private Button finishTodo;
        private Window historyWindow;
        private ComboBox historyPeriod;
        private DatePicker historyDate;
        private ListBox historyList;
        private Button finishSelected;
        private TextBlock historyError;
        internal bool IsEditingTodo { get { return todoInput.IsKeyboardFocusWithin; } }

        private StackPanel BuildTodoEditor()
        {
            var body = new StackPanel();
            body.Children.Add(Heading("告示牌待办"));
            StyleInput(todoInput, "一句话待办");
            todoInput.Margin = new Thickness(0, 8, 0, 6);
            todoInput.KeyDown += delegate(object sender, KeyEventArgs e) {
                if (e.Key == Key.Enter) { AddTodo(); e.Handled = true; }
            };
            body.Children.Add(todoInput);
            var actions = new WrapPanel();
            actions.Children.Add(ActionButton("记下", Accent, AddTodo));
            var history = ActionButton("待办表", CardBg, OpenTodoHistory);
            history.Margin = new Thickness(6, 0, 0, 0);
            actions.Children.Add(history);
            body.Children.Add(actions);
            finishTodo = ActionButton("完成", SageSoft, delegate {
                var item = owner.Todos.Current;
                if (item != null) FinishTodo(item, todoError);
            });
            DockPanel.SetDock(finishTodo, Dock.Right);
            currentTodo.TextWrapping = TextWrapping.Wrap;
            currentTodo.VerticalAlignment = VerticalAlignment.Center;
            var current = new DockPanel { Margin = new Thickness(0, 9, 0, 0), Children = { finishTodo, currentTodo } };
            body.Children.Add(current);
            var visibility = Label(12, Muted);
            visibility.Text = "房间好友可见当前一条，待办表仅自己可见。";
            visibility.TextWrapping = TextWrapping.Wrap;
            body.Children.Add(visibility);
            body.Children.Add(todoError);
            todoError.Text = owner.Todos.LoadError;
            RefreshTodos();
            return body;
        }

        private void AddTodo()
        {
            string error;
            if (!owner.AddTodo(todoInput.Text, out error)) { todoError.Text = error; return; }
            todoError.Text = "";
            todoInput.Clear();
            todoInput.Focus();
            RefreshTodos();
        }

        private void FinishTodo(DeskTodo item, TextBlock feedback)
        {
            string error;
            if (owner.CompleteTodo(item.Id, out error)) { RefreshTodos(); feedback.Text = ""; }
            else feedback.Text = error;
        }

        internal void RefreshTodos()
        {
            var item = owner.Todos.Current;
            currentTodo.Text = item == null ? "暂无待办" : item.SignCaption;
            currentTodo.ToolTip = item == null ? null : item.Text;
            finishTodo.Visibility = item == null ? Visibility.Collapsed : Visibility.Visible;
            UpdateSignButton();
            RefreshTodoHistory();
            RefreshPreview();
        }

        private void OpenTodoHistory()
        {
            if (historyWindow != null) { historyWindow.Activate(); return; }
            historyPeriod = new ComboBox { ItemsSource = new[] { "日", "月", "年" }, SelectedIndex = 0, Width = 54 };
            AutomationProperties.SetName(historyPeriod, "查看维度");
            historyDate = new DatePicker { SelectedDate = DateTime.Today, Width = 139, Margin = new Thickness(5, 0, 5, 0) };
            AutomationProperties.SetName(historyDate, "查看日期");
            var filters = new WrapPanel { Children = { historyPeriod, historyDate,
                ActionButton("上一期", CardBg, delegate { MoveHistory(-1); }), ActionButton("下一期", CardBg, delegate { MoveHistory(1); }) } };
            historyList = new ListBox { Background = CardBg, BorderBrush = Line, Margin = new Thickness(0, 10, 0, 8),
                HorizontalContentAlignment = HorizontalAlignment.Stretch };
            ScrollViewer.SetHorizontalScrollBarVisibility(historyList, ScrollBarVisibility.Disabled);
            AutomationProperties.SetName(historyList, "待办记录");
            var text = new FrameworkElementFactory(typeof(TextBlock));
            text.SetValue(TextBlock.TextWrappingProperty, TextWrapping.Wrap);
            text.SetBinding(TextBlock.TextProperty, new System.Windows.Data.Binding("Label"));
            historyList.ItemTemplate = new DataTemplate { VisualTree = text };
            historyError = Label(12, Danger);
            finishSelected = ActionButton("完成所选待办", SageSoft, delegate {
                var row = historyList.SelectedItem as HistoryRow;
                if (row != null && row.Item != null) FinishTodo(row.Item, historyError);
            });
            historyList.SelectionChanged += delegate {
                var row = historyList.SelectedItem as HistoryRow;
                finishSelected.IsEnabled = row != null && row.Item != null && !row.Item.Completed.HasValue;
            };
            var footer = new DockPanel { Children = { finishSelected, historyError } };
            var content = new DockPanel { Margin = new Thickness(14) };
            DockPanel.SetDock(filters, Dock.Top); DockPanel.SetDock(footer, Dock.Bottom);
            content.Children.Add(filters); content.Children.Add(footer); content.Children.Add(historyList);
            historyWindow = new Window { Title = "待办表", Owner = this, ShowInTaskbar = false, Width = 424, Height = 365,
                MinWidth = 340, MinHeight = 245, Background = Paper, FontFamily = FontFamily,
                WindowStartupLocation = WindowStartupLocation.CenterOwner, Content = content };
            historyWindow.Closed += delegate { historyWindow = null; };
            historyDate.SelectedDateChanged += delegate { RefreshTodoHistory(); };
            historyPeriod.SelectionChanged += delegate { RefreshTodoHistory(); };
            RefreshTodoHistory();
            historyWindow.Show();
        }

        private void MoveHistory(int direction)
        {
            var day = historyDate.SelectedDate ?? DateTime.Today;
            try { historyDate.SelectedDate = historyPeriod.SelectedIndex == 0 ? day.AddDays(direction) :
                historyPeriod.SelectedIndex == 1 ? day.AddMonths(direction) : day.AddYears(direction); }
            catch (ArgumentOutOfRangeException) { }
        }

        private sealed class HistoryRow
        {
            public string Label { get; set; }
            internal DeskTodo Item;
        }

        private void RefreshTodoHistory()
        {
            if (historyWindow == null) return;
            var date = historyDate.SelectedDate ?? DateTime.Today;
            int period = historyPeriod.SelectedIndex;
            var entries = owner.Todos.Items.Where(t => t.Created.Year == date.Year && (period == 2 ||
                (t.Created.Month == date.Month && (period == 1 || t.Created.Day == date.Day))));
            var rows = new System.Collections.Generic.List<HistoryRow>();
            string previous = "";
            foreach (var item in entries.OrderBy(t => t.Created.Date).ThenBy(t => t.Created.TimeOfDay))
            {
                string group = item.Created.ToString(period == 2 ? "yyyy 年 M 月" : "M 月 d 日", CultureInfo.InvariantCulture);
                if (group != previous) { rows.Add(new HistoryRow { Label = group }); previous = group; }
                string status = item.Completed.HasValue ? "☑" : "☐";
                string when = item.Created.ToString(period == 2 ? "MM-dd HH:mm" : "HH:mm", CultureInfo.InvariantCulture);
                string done = item.Completed.HasValue ? "  ·  完成于 " + item.Completed.Value.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture) : "";
                rows.Add(new HistoryRow { Item = item, Label = status + "  " + when + "  " + item.Text + done });
            }
            if (rows.Count == 0) rows.Add(new HistoryRow { Label = "这段时间没有待办记录" });
            historyList.ItemsSource = rows;
            finishSelected.IsEnabled = false;
            historyError.Text = owner.Todos.LoadError;
        }
    }
}
