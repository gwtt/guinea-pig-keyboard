using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace WheekKeys
{
    internal sealed partial class PetSettings : Window
    {
        private static readonly Brush Paper = BrushFrom(255, 254, 249);
        private static readonly Brush CardBg = Brushes.White;
        private static readonly Brush Paper2 = BrushFrom(237, 250, 244);
        private static readonly Brush Ink = BrushFrom(24, 62, 54);
        private static readonly Brush Muted = BrushFrom(79, 104, 95);
        private static readonly Brush Sage = BrushFrom(0, 107, 80);
        private static readonly Brush Accent = BrushFrom(121, 230, 183);
        private static readonly Brush SageSoft = BrushFrom(215, 250, 233);
        private static readonly Brush Line = BrushFrom(191, 220, 204);
        private static readonly Brush Danger = BrushFrom(163, 53, 55);
        private static readonly ControlTemplate ButtonTemplate = CreateButtonTemplate();
        private static readonly ControlTemplate SwitchTemplate = CreateSwitchTemplate();
        private static readonly Lazy<ControlTemplate> SliderTemplate = new Lazy<ControlTemplate>(CreateSliderTemplate);

        private readonly PetWindow owner;
        private readonly Dictionary<string, Button> skinButtons = new Dictionary<string, Button>();
        private readonly Dictionary<string, Button> deskSkinButtons = new Dictionary<string, Button>();
        private readonly Dictionary<string, Button> cursorThemeButtons = new Dictionary<string, Button>();
        private readonly TextBlock cursorStatus = Label(10.5, Muted);
        private readonly UniformGrid skinGrid = new UniformGrid { Columns = 3, Rows = 0, Margin = new Thickness(-2, 6, -2, -2) };
        private readonly TextBlock updateStatus = Label(12, Muted);
        private ToggleButton startupSwitch;
        private readonly StartupRegistration startupRegistration;
        private readonly TextBlock startupStatus = Label(10.5, Muted);
        private Button installUpdate;
        private readonly Dictionary<string, Button> groupButtons = new Dictionary<string, Button>();
        private readonly TextBlock groupCount = Label(12, Muted);
        private string selectedGroup;
        private bool refreshingStartup;

        public PetSettings(PetWindow owner) : this(owner, StartupRegistration.CurrentUser) { }

        internal PetSettings(PetWindow owner, StartupRegistration startupRegistration)
        {
            this.owner = owner;
            this.startupRegistration = startupRegistration;
            Title = "豚鼠键盘";
            Width = 652;
            SizeToContent = SizeToContent.Height;
            MaxHeight = SystemParameters.WorkArea.Height;
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            Topmost = true;
            ShowInTaskbar = false;
            ResizeMode = ResizeMode.CanResizeWithGrip;
            WindowStartupLocation = WindowStartupLocation.Manual;
            UseLayoutRounding = true;
            SnapsToDevicePixels = true;
            FontFamily = new FontFamily("Microsoft YaHei UI, Segoe UI");
            Foreground = Ink;
            TextOptions.SetTextRenderingMode(this, TextRenderingMode.Grayscale);
            selectedGroup = owner.ActiveSkin.Group;
            networkPage = BuildNetworkPage();
            Content = BuildPanel();
            SelectInitialPage();
            SizeChanged += delegate(object sender, SizeChangedEventArgs e) {
                if (e.WidthChanged && e.NewSize.Width != panelLayoutWidth) ReflowPanel();
                if (e.HeightChanged && IsVisible) KeepInWorkArea();
            };
            Activated += delegate { RefreshOwnerControls(); };
            PreviewKeyDown += delegate(object sender, KeyEventArgs e) {
                if (e.Key != Key.Escape) return;
                if (groupOverlay.Visibility == Visibility.Visible) { HideGroupCode(); e.Handled = true; return; }
                if (previewNameEditor.IsVisible) CancelPreviewRename();
                else if (nameEditor.IsVisible) CancelRename();
                else if (currentPage == "装扮" && currentSection == "告示牌" && publicSignEditor.IsExpanded && signInput.Text != owner.SignText)
                    signInput.Text = owner.SignText;
                else Close();
                e.Handled = true;
            };
            owner.Updater.Changed += RefreshUpdate;
            Closed += delegate {
                StopRoomDiscovery();
                noticeTimer.Stop();
                owner.Updater.Changed -= RefreshUpdate;
                owner.SettingsClosed(this);
            };
            RefreshUpdate();
            RefreshState();
        }

        internal void PrepareLayout()
        {
            new System.Windows.Interop.WindowInteropHelper(this).EnsureHandle();
            ApplyTemplate();
            var shell = (FrameworkElement)Content;
            shell.Measure(new Size(Width, MaxHeight));
            shell.Arrange(new Rect(0, 0, Width, shell.DesiredSize.Height));
        }

        internal void PlaceNear(Point cursor, Rect workArea)
        {
            if (selectedGroup != owner.ActiveSkin.Group) ShowSkinGroup(owner.ActiveSkin.Group);
            MaxHeight = workArea.Height;
            MinWidth = Math.Min(320, workArea.Width);
            Width = Math.Min(Width, workArea.Width);
            var shell = (FrameworkElement)Content;
            shell.Measure(new Size(Width, MaxHeight));
            double height = Math.Min(MaxHeight, shell.DesiredSize.Height);
            double x = cursor.X + 10, y = cursor.Y + 10;
            if (x + Width > workArea.Right) x = cursor.X - Width - 10;
            if (y + height > workArea.Bottom) y = cursor.Y - height - 10;
            Left = Math.Max(workArea.Left, Math.Min(x, workArea.Right - Width));
            Top = Math.Max(workArea.Top, Math.Min(y, workArea.Bottom - height));
        }

        private void KeepInWorkArea()
        {
            var source = PresentationSource.FromVisual(this) as System.Windows.Interop.HwndSource;
            if (source == null || source.CompositionTarget == null) return;
            var area = System.Windows.Forms.Screen.FromHandle(source.Handle).WorkingArea;
            var transform = source.CompositionTarget.TransformFromDevice;
            var bounds = new Rect(transform.Transform(new Point(area.Left, area.Top)), transform.Transform(new Point(area.Right, area.Bottom)));
            if (Top + ActualHeight > bounds.Bottom) Top = Math.Max(bounds.Top, bounds.Bottom - ActualHeight);
        }

        private Border BuildSkinsCard()
        {
            StackPanel body = new StackPanel();
            var heading = new DockPanel();
            DockPanel.SetDock(groupCount, Dock.Right);
            heading.Children.Add(groupCount);
            heading.Children.Add(Heading("毛色"));
            body.Children.Add(heading);
            var groups = new UniformGrid { Rows = 1, Margin = new Thickness(0, 4, 0, 1) };
            foreach (string name in new[] { "短毛", "长毛", "趴趴猪" })
            {
                string group = name;
                Button tab = ActionButton(group, Brushes.Transparent, delegate { ShowSkinGroup(group); });
                tab.BorderThickness = new Thickness(0);
                groupButtons.Add(group, tab);
                groups.Children.Add(tab);
            }
            body.Children.Add(groups);
            body.Children.Add(skinGrid);
            BuildSkinButtons();
            return CardFrame(body);
        }

        private Border BuildAccessoriesCard()
        {
            StackPanel rows = new StackPanel();
            TextBlock accessoryStatus = new TextBlock { TextWrapping = TextWrapping.Wrap, Foreground = Danger, Visibility = Visibility.Collapsed };
            rows.Children.Add(AccessoryRow("墨镜", "sunglasses", PetAccessories.Sunglasses, accessoryStatus));
            rows.Children.Add(Divider());
            rows.Children.Add(AccessoryRow("耳机", "headphones", PetAccessories.Headphones, accessoryStatus));
            rows.Children.Add(accessoryStatus);
            Border card = Card("饰品", rows);
            return card;
        }

        private Grid AccessoryRow(string label, string id, PetAccessories accessory, TextBlock status)
        {
            ToggleButton toggle = null;
            bool refreshing = false;
            toggle = MakeSwitch((owner.Accessories & accessory) != 0, delegate(bool wear) {
                if (refreshing) return;
                if (owner.SetAccessory(accessory, wear)) { status.Visibility = Visibility.Collapsed; RefreshPreview(); return; }
                refreshing = true;
                toggle.IsChecked = (owner.Accessories & accessory) != 0;
                refreshing = false;
                status.Text = "饰品保存失败，请检查本地设置文件后重试。";
                status.Visibility = Visibility.Visible;
            });
            AutomationProperties.SetAutomationId(toggle, "accessory-" + id);
            return BuildToggleRow(label, toggle);
        }

        private Border BuildDeskSkinsCard()
        {
            UniformGrid grid = new UniformGrid { Columns = 2, Rows = 0, Margin = new Thickness(-2, 0, -2, -2) };
            foreach (DeskSkin desk in DeskSkin.All)
            {
                DeskSkin current = desk;
                StackPanel content = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
                content.Children.Add(new Image { Source = current.SwatchImage(), Width = 18, Height = 14, Stretch = Stretch.Uniform });
                content.Children.Add(new TextBlock { Text = current.Name, FontSize = 12, VerticalAlignment = VerticalAlignment.Center, Foreground = Ink, Margin = new Thickness(5, 0, 0, 0), TextTrimming = TextTrimming.CharacterEllipsis, ToolTip = current.Name });
                Button button = MakeButton(content, Paper, Ink, double.NaN, 40);
                button.HorizontalContentAlignment = HorizontalAlignment.Left;
                button.Padding = new Thickness(6, 2, 4, 2);
                button.Margin = new Thickness(2);
                button.Tag = current.Id;
                AutomationProperties.SetAutomationId(button, "desk-" + current.Id);
                AutomationProperties.SetName(button, current.Name);
                button.Click += delegate { owner.SetDeskSkin(current); RefreshState(); };
                deskSkinButtons[current.Id] = button;
                grid.Children.Add(button);
            }
            Border card = Card("键盘和鼠标", grid);
            return card;
        }

        private Border BuildCursorThemesCard()
        {
            StackPanel body = new StackPanel();
            UniformGrid grid = new UniformGrid { Columns = 2, Rows = 0, Margin = new Thickness(-2, 0, -2, -2) };
            foreach (CursorTheme theme in CursorTheme.All)
            {
                CursorTheme current = theme;
                StackPanel content = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
                if (!current.IsSystem)
                {
                    BitmapSource preview = LoadSettingsImage("cursor-" + current.Id + "-arrow.png");
                    if (preview != null)
                        content.Children.Add(new Image { Source = preview, Width = 18, Height = 18, Stretch = Stretch.Uniform });
                }
                else
                {
                    content.Children.Add(new Border
                    {
                        Width = 14, Height = 14, CornerRadius = new CornerRadius(7), Margin = new Thickness(2, 0, 2, 0),
                        Background = Paper2, BorderBrush = Muted, BorderThickness = new Thickness(1)
                    });
                }
                content.Children.Add(new TextBlock
                {
                    Text = current.Name, FontSize = 12, VerticalAlignment = VerticalAlignment.Center,
                    Foreground = Ink, Margin = new Thickness(6, 0, 0, 0), TextTrimming = TextTrimming.CharacterEllipsis
                });
                Button button = MakeButton(content, Paper, Ink, double.NaN, 40);
                button.HorizontalContentAlignment = HorizontalAlignment.Left;
                button.Padding = new Thickness(7, 2, 5, 2);
                button.Margin = new Thickness(2);
                button.Tag = current.Id;
                button.ToolTip = current.Description;
                AutomationProperties.SetAutomationId(button, "cursor-" + current.Id);
                AutomationProperties.SetName(button, current.Name);
                button.Click += delegate
                {
                    string message = owner.SetCursorTheme(current);
                    cursorStatus.Text = owner.ActiveCursorTheme == current ? "" : message;
                    cursorStatus.Visibility = string.IsNullOrEmpty(cursorStatus.Text) ? Visibility.Collapsed : Visibility.Visible;
                    RefreshState();
                };
                cursorThemeButtons[current.Id] = button;
                grid.Children.Add(button);
            }
            body.Children.Add(grid);
            cursorStatus.TextWrapping = TextWrapping.Wrap;
            cursorStatus.Margin = new Thickness(1, 6, 1, 0);
            cursorStatus.Visibility = Visibility.Collapsed;
            body.Children.Add(cursorStatus);
            Border card = Card("鼠标指针", body);
            return card;
        }

        private void BuildSkinButtons()
        {
            foreach (PetSkin skin in PetSkin.All)
            {
                PetSkin current = skin;
                var portrait = new Image { Width = 54, Height = 28, Stretch = Stretch.Uniform };
                portrait.IsVisibleChanged += delegate { if (portrait.IsVisible && portrait.Source == null) portrait.Source = Portrait(current); };
                RenderOptions.SetBitmapScalingMode(portrait, BitmapScalingMode.NearestNeighbor);
                var name = Label(12, Ink);
                name.Text = skin.Name;
                name.HorizontalAlignment = HorizontalAlignment.Center;
                var content = new Grid();
                content.Children.Add(new StackPanel { VerticalAlignment = VerticalAlignment.Center, Children = { portrait, name } });
                var mark = Label(12, Sage);
                mark.Text = "✓";
                mark.FontWeight = FontWeights.Bold;
                mark.HorizontalAlignment = HorizontalAlignment.Right;
                mark.VerticalAlignment = VerticalAlignment.Top;
                content.Children.Add(mark);
                Button button = MakeButton(content, CardBg, Ink, double.NaN, 55);
                button.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                button.VerticalContentAlignment = VerticalAlignment.Stretch;
                button.Padding = new Thickness(4, 2, 4, 3);
                button.Margin = new Thickness(2);
                button.Tag = skin.Group;
                AutomationProperties.SetAutomationId(button, "skin-" + skin.Id);
                AutomationProperties.SetName(button, skin.Name);
                button.Click += delegate { owner.SetSkin(current); RefreshState(); };
                skinButtons.Add(skin.Id, button);
                skinGrid.Children.Add(button);
            }
            ShowSkinGroup(selectedGroup);
        }

        private void ShowSkinGroup(string name)
        {
            selectedGroup = name;
            int count = 0;
            foreach (FrameworkElement tile in skinGrid.Children)
            {
                bool shown = (string)tile.Tag == name;
                tile.Visibility = shown ? Visibility.Visible : Visibility.Collapsed;
                if (shown) count++;
            }
            groupCount.Text = count + " 款";
            foreach (var tab in groupButtons)
            {
                bool active = tab.Key == name;
                tab.Value.Background = active ? SageSoft : Brushes.Transparent;
                TextBlock label = (TextBlock)tab.Value.Content;
                label.Foreground = active ? Sage : Muted;
                label.FontWeight = active ? FontWeights.SemiBold : FontWeights.Normal;
            }
        }

        private void SetStartupEnabled(bool enabled)
        {
            if (refreshingStartup) return;
            string error = null;
            try { startupRegistration.SetEnabled(enabled); }
            catch (Exception ex) { error = "无法修改启动项：" + ex.Message; }
            RefreshStartup(error);
        }

        private void RefreshStartup(string message)
        {
            refreshingStartup = true;
            try
            {
                StartupRegistration.State state = startupRegistration.Read();
                startupSwitch.IsChecked = state == StartupRegistration.State.On;
                startupSwitch.IsEnabled = state != StartupRegistration.State.DisabledByWindows;
                if (message == null && state == StartupRegistration.State.DisabledByWindows)
                    message = "请在 Windows 设置的「应用 → 启动」中启用 WheekKeys。";
                if (message == null && state == StartupRegistration.State.DifferentPath)
                    message = "启动项指向其他位置。开启后将使用当前的桌宠。";
            }
            catch (Exception ex)
            {
                startupSwitch.Visibility = Visibility.Hidden;
                message = "无法读取启动项：" + ex.Message;
            }
            finally { refreshingStartup = false; }
            startupStatus.Text = message ?? "";
            startupStatus.Visibility = message == null ? Visibility.Collapsed : Visibility.Visible;
        }

        private void RefreshUpdate()
        {
            AppUpdater updater = owner.Updater;
            AppUpdater.Release latest = updater.Available;
            installUpdate.Visibility = latest == null ? Visibility.Collapsed : Visibility.Visible;
            aboutTab.Content = latest == null ? "关于" : "更新";
            installUpdate.IsEnabled = !updater.Busy;
            installUpdate.ToolTip = latest == null ? null : ("更新到 v" + latest.Version + "\n" + latest.Notes).TrimEnd();
            updateStatus.Text = updater.Status;
            updateStatus.Visibility = string.IsNullOrEmpty(updater.Status) ? Visibility.Collapsed : Visibility.Visible;
        }

        private static Border Card(string title, UIElement body)
        {
            StackPanel stack = new StackPanel();
            var heading = Heading(title);
            heading.Margin = new Thickness(0, 0, 0, 9);
            stack.Children.Add(heading);
            stack.Children.Add(body);
            return CardFrame(stack);
        }

        private static Border CardFrame(UIElement child)
        {
            return new Border
            {
                Background = CardBg,
                BorderBrush = Line,
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(10, 8, 10, 8),
                Child = child
            };
        }

        private static Border Divider()
        {
            return new Border { Height = 1, Background = Paper2, Margin = new Thickness(0, 5, 0, 5) };
        }

        private Grid BuildToggleRow(string label, ToggleButton toggle)
        {
            AutomationProperties.SetName(toggle, label);
            Grid row = new Grid { MinHeight = 34 };
            row.ColumnDefinitions.Add(new ColumnDefinition());
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var text = Label(13, Ink);
            text.Text = label;
            text.TextWrapping = TextWrapping.Wrap;
            row.Children.Add(text);
            toggle.VerticalAlignment = VerticalAlignment.Center;
            Grid.SetColumn(toggle, 1);
            row.Children.Add(toggle);
            return row;
        }

        private StackPanel SliderRow(string label, string id, double initial, Action<double> change)
        {
            var value = Label(10.5, Ink);
            value.FontWeight = FontWeights.SemiBold;
            Border badge = new Border
            {
                Background = SageSoft,
                CornerRadius = new CornerRadius(7),
                Padding = new Thickness(7, 2, 7, 2),
                Child = value
            };
            DockPanel header = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
            DockPanel.SetDock(badge, Dock.Right);
            header.Children.Add(badge);
            header.Children.Add(new TextBlock { Text = label, FontSize = 12, Foreground = Ink, VerticalAlignment = VerticalAlignment.Center });

            var slider = new Slider
            {
                Minimum = 0,
                Maximum = 100,
                Value = initial,
                TickFrequency = 1,
                IsSnapToTickEnabled = true,
                IsMoveToPointEnabled = true,
                Height = 20,
                Template = SliderTemplate.Value,
                Cursor = Cursors.Hand
            };
            AutomationProperties.SetName(slider, label);
            AutomationProperties.SetAutomationId(slider, id);
            displaySliders.Add(id, slider);
            Action update = delegate { value.Text = Math.Round(slider.Value).ToString("0", CultureInfo.InvariantCulture) + "%"; };
            update();
            slider.ValueChanged += delegate { update(); if (!syncingOwner) { change(slider.Value); RefreshPreview(); } };
            return new StackPanel { Margin = new Thickness(0, 1, 0, 1), Children = { header, slider } };
        }

        private ToggleButton MakeSwitch(bool isChecked, Action<bool> change)
        {
            ToggleButton toggle = new ToggleButton
            {
                Width = 40,
                Height = 22,
                Margin = new Thickness(8, 0, 0, 0),
                IsChecked = isChecked,
                Background = Line,
                BorderThickness = new Thickness(0),
                Template = SwitchTemplate,
                Cursor = Cursors.Hand
            };
            toggle.Checked += delegate { if (!syncingOwner) change(true); };
            toggle.Unchecked += delegate { if (!syncingOwner) change(false); };
            return toggle;
        }

        private Button MakeButton(UIElement content, Brush background, Brush foreground, double width, double height)
        {
            Button button = new Button
            {
                Content = content,
                Width = width,
                Height = height,
                Background = background,
                Foreground = foreground,
                BorderBrush = Line,
                BorderThickness = new Thickness(1),
                Padding = new Thickness(8, 3, 8, 3),
                HorizontalContentAlignment = HorizontalAlignment.Center,
                VerticalContentAlignment = VerticalAlignment.Center,
                Template = ButtonTemplate,
                Cursor = Cursors.Hand
            };
            return button;
        }

        internal void RefreshOwnerControls()
        {
            syncingOwner = true;
            try
            {
                if (desktopControls != null)
                {
                    labelsSwitch.IsChecked = owner.LabelsVisible;
                    passSwitch.IsChecked = owner.MouseClickThrough;
                    displaySliders["pet-size"].Value = owner.SizePercent;
                    displaySliders["pet-opacity"].Value = owner.Opacity * 100;
                }
            }
            finally { syncingOwner = false; }
            RefreshState();
        }

        private void RefreshState()
        {
            RefreshPreview();
            foreach (PetSkin skin in PetSkin.All)
            {
                Button button = skinButtons[skin.Id];
                bool selected = owner.ActiveSkin.Id == skin.Id;
                button.Background = selected ? SageSoft : CardBg;
                button.BorderBrush = selected ? Sage : Line;
                button.BorderThickness = new Thickness(selected ? 1.4 : 1);
                ((Grid)button.Content).Children[1].Visibility = selected ? Visibility.Visible : Visibility.Hidden;
                button.ToolTip = selected ? skin.Name + "（当前）" : skin.Name;
            }
            foreach (DeskSkin desk in DeskSkin.All)
            {
                Button button;
                if (!deskSkinButtons.TryGetValue(desk.Id, out button)) continue;
                bool selected = owner.ActiveDeskSkin.Id == desk.Id;
                button.Background = selected ? SageSoft : CardBg;
                button.BorderBrush = selected ? Sage : Line;
                button.BorderThickness = new Thickness(selected ? 1.4 : 1);
                button.ToolTip = selected ? desk.Name + "（当前）" : desk.Name;
            }
            foreach (CursorTheme theme in CursorTheme.All)
            {
                Button button;
                if (!cursorThemeButtons.TryGetValue(theme.Id, out button)) continue;
                bool selected = owner.ActiveCursorTheme.Id == theme.Id;
                button.Background = selected ? SageSoft : CardBg;
                button.BorderBrush = selected ? Sage : Line;
                button.BorderThickness = new Thickness(selected ? 1.4 : 1);
                button.ToolTip = selected ? theme.Name + "（当前）" : theme.Description;
            }
        }

        private static BitmapSource LoadSettingsImage(string resource)
        {
            try
            {
                using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resource))
                {
                    if (stream == null) return null;
                    BitmapImage image = new BitmapImage();
                    image.BeginInit();
                    image.CacheOption = BitmapCacheOption.OnLoad;
                    image.StreamSource = stream;
                    image.EndInit();
                    image.Freeze();
                    return image;
                }
            }
            catch { return null; }
        }

        private static ControlTemplate CreateButtonTemplate()
        {
            FrameworkElementFactory face = new FrameworkElementFactory(typeof(Border), "Face");
            face.SetValue(Border.CornerRadiusProperty, new CornerRadius(8));
            face.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
            face.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(Control.BorderBrushProperty));
            face.SetValue(Border.BorderThicknessProperty, new TemplateBindingExtension(Control.BorderThicknessProperty));
            FrameworkElementFactory content = new FrameworkElementFactory(typeof(ContentPresenter));
            content.SetValue(ContentPresenter.ContentProperty, new TemplateBindingExtension(ContentControl.ContentProperty));
            content.SetValue(ContentPresenter.ContentTemplateProperty, new TemplateBindingExtension(ContentControl.ContentTemplateProperty));
            content.SetValue(ContentPresenter.HorizontalAlignmentProperty, new TemplateBindingExtension(Control.HorizontalContentAlignmentProperty));
            content.SetValue(ContentPresenter.VerticalAlignmentProperty, new TemplateBindingExtension(Control.VerticalContentAlignmentProperty));
            content.SetValue(FrameworkElement.MarginProperty, new TemplateBindingExtension(Control.PaddingProperty));
            face.AppendChild(content);
            ControlTemplate template = new ControlTemplate(typeof(ButtonBase)) { VisualTree = face };
            Trigger hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hover.Setters.Add(new Setter(Border.BorderBrushProperty, Sage, "Face"));
            Trigger pressed = new Trigger { Property = ButtonBase.IsPressedProperty, Value = true };
            pressed.Setters.Add(new Setter(UIElement.OpacityProperty, 0.78, "Face"));
            Trigger focused = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            focused.Setters.Add(new Setter(Border.BorderBrushProperty, Sage, "Face"));
            template.Triggers.Add(focused);
            template.Triggers.Add(hover);
            template.Triggers.Add(pressed);
            return template;
        }

        private static ControlTemplate CreateSwitchTemplate()
        {
            FrameworkElementFactory track = new FrameworkElementFactory(typeof(Border), "Track");
            track.SetValue(Border.CornerRadiusProperty, new CornerRadius(11));
            track.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
            FrameworkElementFactory knob = new FrameworkElementFactory(typeof(Ellipse), "Knob");
            knob.SetValue(FrameworkElement.WidthProperty, 16.0);
            knob.SetValue(FrameworkElement.HeightProperty, 16.0);
            knob.SetValue(FrameworkElement.MarginProperty, new Thickness(3));
            knob.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Left);
            knob.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
            knob.SetValue(Shape.FillProperty, Brushes.White);
            knob.SetValue(UIElement.EffectProperty, new DropShadowEffect { BlurRadius = 3, ShadowDepth = 1, Opacity = 0.22 });
            track.AppendChild(knob);
            ControlTemplate template = new ControlTemplate(typeof(ToggleButton)) { VisualTree = track };
            Trigger checkedState = new Trigger { Property = ToggleButton.IsCheckedProperty, Value = true };
            checkedState.Setters.Add(new Setter(Border.BackgroundProperty, Sage, "Track"));
            checkedState.Setters.Add(new Setter(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Right, "Knob"));
            template.Triggers.Add(checkedState);
            return template;
        }

        private static ControlTemplate CreateSliderTemplate()
        {
            const string xaml =
                "<ControlTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' " +
                "xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' TargetType='Slider'>" +
                "<Grid VerticalAlignment='Center'>" +
                "<Border Height='6' CornerRadius='3' Background='#DAEEE3' VerticalAlignment='Center'/>" +
                "<Track x:Name='PART_Track'>" +
                "<Track.DecreaseRepeatButton>" +
                "<RepeatButton Command='Slider.DecreaseLarge' Focusable='False'>" +
                "<RepeatButton.Template><ControlTemplate TargetType='RepeatButton'>" +
                "<Border Height='6' CornerRadius='3' Background='#008864' VerticalAlignment='Center'/>" +
                "</ControlTemplate></RepeatButton.Template></RepeatButton>" +
                "</Track.DecreaseRepeatButton>" +
                "<Track.IncreaseRepeatButton>" +
                "<RepeatButton Command='Slider.IncreaseLarge' Focusable='False'>" +
                "<RepeatButton.Template><ControlTemplate TargetType='RepeatButton'>" +
                "<Border Height='6' Background='Transparent' VerticalAlignment='Center'/>" +
                "</ControlTemplate></RepeatButton.Template></RepeatButton>" +
                "</Track.IncreaseRepeatButton>" +
                "<Track.Thumb>" +
                "<Thumb Width='16' Height='16' Cursor='Hand'>" +
                "<Thumb.Template><ControlTemplate TargetType='Thumb'>" +
                "<Ellipse Fill='#FFFFFF' Stroke='#008864' StrokeThickness='2'>" +
                "<Ellipse.Effect><DropShadowEffect BlurRadius='4' ShadowDepth='1' Opacity='0.22'/></Ellipse.Effect>" +
                "</Ellipse>" +
                "</ControlTemplate></Thumb.Template></Thumb>" +
                "</Track.Thumb>" +
                "</Track></Grid></ControlTemplate>";
            return (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml);
        }

        private static Brush BrushFrom(byte r, byte g, byte b)
        {
            var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
            brush.Freeze();
            return brush;
        }
    }
}
