using System;
using System.Collections.Generic;
using System.Reflection;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace WheekKeys
{
    internal sealed partial class PetSettings
    {
        private readonly Grid workbench = new Grid(), editors = new Grid();
        private readonly Dictionary<string, UIElement> sections = new Dictionary<string, UIElement>();
        private readonly Dictionary<string, Slider> displaySliders = new Dictionary<string, Slider>();
        private readonly StackPanel sectionBar = new StackPanel { Orientation = Orientation.Horizontal };
        private Border sectionStrip;
        private readonly TextBox signInput = new TextBox(), previewNameInput = new TextBox();
        private readonly TextBlock signCount = Label(12, Muted), signMessage = Label(12, Danger);
        private readonly TextBlock previewName = Label(21, Ink), previewCoat = Label(12, Muted), nameError = Label(12, Danger);
        private readonly StackPanel previewNameEditor = new StackPanel(), identity = new StackPanel();
        private readonly PixelPetScene previewScene = new PixelPetScene(false);
        private readonly DispatcherTimer noticeTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        private ScrollViewer outfitScroll, moreScroll;
        private bool syncingOwner;
        private ToggleButton labelsSwitch, passSwitch;
        private Border sceneCard;
        private Viewbox sceneBox;
        private Grid stage;
        private Button restore, saveSign;
        private TextBlock brand;
        private RadioButton outfitTab, coatTab, moreTab;
        private UIElement desktopControls;
        private string currentPage, currentSection, draftPreview;

        private static TextBlock Heading(string text)
        {
            var heading = Label(16, Ink);
            heading.FontWeight = FontWeights.Bold;
            heading.Text = text;
            return heading;
        }

        private static ScrollViewer Scroller(UIElement contents)
        {
            return new ScrollViewer { Content = contents, VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, HorizontalContentAlignment = HorizontalAlignment.Stretch };
        }

        private Border BuildPanel()
        {
            var layout = new Grid();
            layout.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            layout.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            layout.RowDefinitions.Add(new RowDefinition());
            layout.Children.Add(BuildToolbar());
            foreach (string name in new[] { "毛色", "饰品", "键鼠", "指针", "告示牌" })
            {
                var tab = NavigationTab(name, "outfitSections", SelectSection);
                if (name == "毛色") coatTab = tab;
                sectionBar.Children.Add(tab);
            }
            sectionStrip = new Border { Margin = new Thickness(16, 8, 16, 0), BorderBrush = Line,
                BorderThickness = new Thickness(0, 0, 0, 1), Child = sectionBar };
            Grid.SetRow(sectionStrip, 1);
            layout.Children.Add(sectionStrip);
            sections.Add("毛色", BuildSkinsCard());
            sections.Add("饰品", BuildAccessoriesCard());
            sections.Add("键鼠", BuildDeskSkinsCard());
            sections.Add("指针", BuildCursorThemesCard());
            sections.Add("告示牌", BuildSignEditor());
            foreach (UIElement section in sections.Values) editors.Children.Add(section);
            desktopControls = BuildDesktop();
            editors.Children.Add(desktopControls);
            sceneCard = BuildPreview();
            workbench.Children.Add(sceneCard);
            workbench.Children.Add(editors);
            outfitScroll = Scroller(workbench);
            moreScroll = Scroller(BuildMore());
            foreach (FrameworkElement page in new FrameworkElement[] { outfitScroll, networkPage, moreScroll })
            {
                page.Margin = new Thickness(15, 12, 15, 14);
                page.VerticalAlignment = VerticalAlignment.Stretch;
                Grid.SetRow(page, 2);
                layout.Children.Add(page);
            }
            return new Border { Background = Paper, CornerRadius = new CornerRadius(15), Padding = new Thickness(0),
                BorderBrush = Line, BorderThickness = new Thickness(1, 1, 1, 3), Margin = new Thickness(5), Child = layout };
        }

        private Border BuildToolbar()
        {
            var bar = new Grid();
            bar.ColumnDefinitions.Add(new ColumnDefinition());
            bar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            bar.ColumnDefinitions.Add(new ColumnDefinition());
            var brandArea = new StackPanel { Orientation = Orientation.Horizontal, Background = Brushes.Transparent };
            var avatar = new Image { Source = Portrait(PetSkin.All[0]), Width = 27, Height = 27, Stretch = Stretch.Uniform };
            RenderOptions.SetBitmapScalingMode(avatar, BitmapScalingMode.NearestNeighbor);
            brand = Heading("豚鼠键盘");
            brand.Margin = new Thickness(7, 0, 0, 0);
            brandArea.Children.Add(new Border { Width = 34, Height = 34, Background = BrushFrom(255, 234, 175),
                BorderBrush = BrushFrom(234, 190, 101), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(8), Child = avatar });
            brandArea.Children.Add(brand);
            brandArea.MouseLeftButtonDown += delegate(object sender, MouseButtonEventArgs e) { if (e.LeftButton == MouseButtonState.Pressed) DragMove(); };
            bar.Children.Add(brandArea);
            var main = new StackPanel { Orientation = Orientation.Horizontal };
            outfitTab = NavigationTab("装扮", "settingsPages", SelectPage);
            main.Children.Add(outfitTab);
            main.Children.Add(NavigationTab("桌面", "settingsPages", SelectPage));
            main.Children.Add(NavigationTab("房间", "settingsPages", SelectPage));
            var nav = new Border { Background = Paper2, BorderBrush = Line, BorderThickness = new Thickness(1),
                Padding = new Thickness(2), CornerRadius = new CornerRadius(9), Child = main };
            Grid.SetColumn(nav, 1);
            bar.Children.Add(nav);
            var right = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            moreTab = NavigationTab("更多", "settingsPages", SelectPage);
            right.Children.Add(moreTab);
            var close = ActionButton("×", CardBg, Close);
            close.Width = 32;
            close.Height = 31;
            close.Padding = new Thickness(0);
            ((TextBlock)close.Content).FontSize = 18;
            AutomationProperties.SetName(close, "收起面板");
            AutomationProperties.SetAutomationId(close, "close-panel");
            right.Children.Add(close);
            Grid.SetColumn(right, 2);
            bar.Children.Add(right);
            return new Border { CornerRadius = new CornerRadius(14, 14, 0, 0), BorderThickness = new Thickness(0, 0, 0, 1),
                BorderBrush = Line, Padding = new Thickness(12, 11, 12, 11), Child = bar,
                Background = new LinearGradientBrush(Color.FromRgb(221, 255, 240), Color.FromRgb(255, 249, 222), 8) };
        }

        private RadioButton NavigationTab(string title, string group, Action<string> select)
        {
            var tab = new RadioButton { Content = title, GroupName = group, Template = ButtonTemplate, Foreground = Muted,
                FontSize = 13, Padding = new Thickness(10, 4, 10, 4), Height = 31, Margin = new Thickness(1, 0, 1, 0),
                Cursor = Cursors.Hand, Background = Brushes.Transparent, BorderBrush = Brushes.Transparent,
                BorderThickness = new Thickness(1), VerticalContentAlignment = VerticalAlignment.Center, HorizontalContentAlignment = HorizontalAlignment.Center };
            AutomationProperties.SetName(tab, title);
            tab.Checked += delegate {
                tab.Background = group == "settingsPages" ? Accent : SageSoft;
                tab.Foreground = Ink; tab.FontWeight = FontWeights.Bold;
                tab.BorderBrush = group == "settingsPages" ? Sage : Line;
                select(title);
            };
            tab.Unchecked += delegate { tab.Background = Brushes.Transparent; tab.Foreground = Muted; tab.BorderBrush = Brushes.Transparent; tab.FontWeight = FontWeights.Normal; };
            return tab;
        }

        private void SelectInitialPage()
        {
            coatTab.IsChecked = true;
            outfitTab.IsChecked = true;
        }

        private void SelectPage(string page)
        {
            if (currentPage == "房间" && page != currentPage) StopRoomDiscovery();
            currentPage = page;
            sectionStrip.Visibility = page == "装扮" ? Visibility.Visible : Visibility.Collapsed;
            outfitScroll.Visibility = page == "装扮" || page == "桌面" ? Visibility.Visible : Visibility.Collapsed;
            moreScroll.Visibility = page == "更多" ? Visibility.Visible : Visibility.Collapsed;
            networkPage.Visibility = page == "房间" ? Visibility.Visible : Visibility.Collapsed;
            SelectSection(currentSection);
            if (page == "房间") RefreshActivity();
        }

        private void SelectSection(string section)
        {
            currentSection = section;
            foreach (var pair in sections)
                pair.Value.Visibility = currentPage == "装扮" && section == pair.Key ? Visibility.Visible : Visibility.Collapsed;
            desktopControls.Visibility = currentPage == "桌面" ? Visibility.Visible : Visibility.Collapsed;
            outfitScroll.ScrollToTop();
            ReflowPanel();
        }

        private static void ArrangePair(Grid grid, bool compact, double first, double second)
        {
            if (grid.Children.Count != 2) return;
            grid.ColumnDefinitions.Clear();
            grid.RowDefinitions.Clear();
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(first, GridUnitType.Star) });
            if (compact) grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            else grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(second, GridUnitType.Star) });
            var next = (FrameworkElement)grid.Children[1];
            Grid.SetColumn(next, compact ? 0 : 1);
            Grid.SetRow(next, compact ? 1 : 0);
            next.Margin = compact ? new Thickness(0, 10, 0, 0) : new Thickness(12, 0, 0, 0);
        }

        private void ReflowPanel()
        {
            bool compact = (ActualWidth > 0 ? ActualWidth : Width) < 570;
            bool sign = currentPage == "装扮" && currentSection == "告示牌";
            brand.Visibility = (ActualWidth > 0 ? ActualWidth : Width) < 470 ? Visibility.Collapsed : Visibility.Visible;
            ArrangePair(workbench, compact, sign ? 1.3 : 0.94, 1);
            ArrangePair(lobbyColumns, compact, 1.15, 1);
            ArrangePair(moreColumns, compact, 1, 0.9);
            stage.Height = compact ? (sign ? 163 : 142) : (sign ? 224 : 200);
            var signEditor = (Border)sections["告示牌"];
            ((StackPanel)signEditor.Child).VerticalAlignment = VerticalAlignment.Center;
            signEditor.MinHeight = sign && !compact ? stage.Height + 2 : 0;
            signEditor.CornerRadius = sign && !compact ? new CornerRadius(0, 10, 10, 0) : new CornerRadius(10);
            sceneCard.CornerRadius = sign && !compact ? new CornerRadius(10, 0, 0, 10) : new CornerRadius(10);
            if (sign && !compact) editors.Margin = new Thickness(-1, 0, 0, 0);
            sceneCard.VerticalAlignment = VerticalAlignment.Top;
            editors.VerticalAlignment = VerticalAlignment.Top;
            RefreshPreview();
        }

        private UIElement BuildDesktop()
        {
            var content = new StackPanel();
            var display = new StackPanel();
            display.Children.Add(SliderRow("大小", "pet-size", owner.SizePercent, owner.SetSizePercent));
            display.Children.Add(Divider());
            display.Children.Add(SliderRow("透明度", "pet-opacity", owner.Opacity * 100, owner.SetOpacityPercent));
            content.Children.Add(Card("显示", display));
            var switches = new StackPanel();
            labelsSwitch = MakeSwitch(owner.LabelsVisible, delegate(bool value) { owner.SetLabels(value); RefreshPreview(); });
            passSwitch = MakeSwitch(owner.MouseClickThrough, owner.SetClickThrough);
            startupSwitch = MakeSwitch(false, SetStartupEnabled);
            AutomationProperties.SetAutomationId(labelsSwitch, "toggle-key-bubbles");
            AutomationProperties.SetAutomationId(passSwitch, "toggle-mouse-pass-through");
            AutomationProperties.SetAutomationId(startupSwitch, "toggle-start-at-login");
            switches.Children.Add(BuildToggleRow("按键气泡", labelsSwitch));
            switches.Children.Add(BuildToggleRow("鼠标穿透", passSwitch));
            switches.Children.Add(BuildToggleRow("开机自启", startupSwitch));
            startupStatus.TextWrapping = TextWrapping.Wrap;
            switches.Children.Add(startupStatus);
            RefreshStartup(null);
            var behavior = Card("交互", switches);
            behavior.Margin = new Thickness(0, 10, 0, 0);
            content.Children.Add(behavior);
            return content;
        }

        private readonly Grid moreColumns = new Grid();

        private UIElement BuildMore()
        {
            var actions = new StackPanel();
            string version = typeof(PetSettings).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>().InformationalVersion;
            var versionLabel = Label(12, Muted);
            versionLabel.Text = "v" + version;
            actions.Children.Add(versionLabel);
            installUpdate = ActionButton("更新到最新版本", Accent, async delegate { await owner.InstallUpdateAsync(); });
            AutomationProperties.SetAutomationId(installUpdate, "install-update");
            actions.Children.Add(installUpdate);
            actions.Children.Add(updateStatus);
            actions.Children.Add(Divider());
            actions.Children.Add(ActionButton("反馈问题", Paper2, owner.OpenFeedback));
            var support = ActionButton("爱发电支持", Paper2, delegate { PetWindow.OpenLink("https://afdian.com/a/guinea_pig_garden", "爱发电"); });
            support.Margin = new Thickness(0, 6, 0, 6);
            actions.Children.Add(support);
            var exit = ActionButton("退出桌宠", CardBg, owner.Close);
            ((TextBlock)exit.Content).Foreground = Danger;
            AutomationProperties.SetAutomationId(exit, "exit");
            actions.Children.Add(exit);
            moreColumns.Children.Add(Card("关于", actions));
            var code = new Image { Source = LoadSettingsImage("qq-group.png"), Stretch = Stretch.Uniform, Width = 145, Height = 145 };
            AutomationProperties.SetName(code, "QQ 群二维码");
            moreColumns.Children.Add(Card("QQ 交流群", code));
            moreColumns.VerticalAlignment = VerticalAlignment.Top;
            return moreColumns;
        }
    }
}
