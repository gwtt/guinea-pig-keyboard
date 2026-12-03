using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace WheekKeys
{
    internal sealed partial class PetSettings
    {
        private Border BuildPreview()
        {
            stage = new Grid { ClipToBounds = true };
            stage.Children.Add(new GardenBackdrop());
            stage.SizeChanged += delegate { stage.Clip = new RectangleGeometry(new Rect(stage.RenderSize), 8, 8); };
            sceneBox = new Viewbox { Child = previewScene, Stretch = Stretch.Uniform,
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom };
            RenderOptions.SetBitmapScalingMode(sceneBox, BitmapScalingMode.NearestNeighbor);
            stage.Children.Add(sceneBox);
            restore = ActionButton("恢复显示", Accent, delegate {
                if (owner.SizePercent == 0) displaySliders["pet-size"].Value = 60;
                if (owner.Opacity == 0) displaySliders["pet-opacity"].Value = 100;
            });
            AutomationProperties.SetAutomationId(restore, "restore-pet");
            restore.HorizontalAlignment = HorizontalAlignment.Center;
            restore.VerticalAlignment = VerticalAlignment.Center;
            stage.Children.Add(restore);

            var rename = ActionButton("改昵称", Paper2, delegate {
                previewNameInput.Text = owner.Nickname;
                nameError.Visibility = Visibility.Collapsed;
                previewNameEditor.Visibility = Visibility.Visible;
                previewNameInput.Focus();
                previewNameInput.SelectAll();
            });
            DockPanel.SetDock(rename, Dock.Right);
            previewName.FontWeight = FontWeights.Bold;
            previewName.TextTrimming = TextTrimming.CharacterEllipsis;
            var headline = new DockPanel { Children = { rename, previewName } };
            previewCoat.Margin = new Thickness(0);
            var tryKey = ActionButton("试敲键盘", Paper2, delegate { previewScene.PressKey(0x1e); });
            AutomationProperties.SetName(tryKey, "试敲键盘");
            var key = Label(11, Sage);
            key.Text = "A";
            key.FontFamily = new FontFamily("Consolas");
            var keyCap = new Border { BorderBrush = Line, Background = CardBg, BorderThickness = new Thickness(1, 1, 1, 2),
                CornerRadius = new CornerRadius(3), Padding = new Thickness(4, 0, 4, 0), Margin = new Thickness(0, 0, 5, 0), Child = key };
            var tryLabel = Label(12, Ink);
            tryLabel.Text = "试敲键盘";
            tryKey.Content = new StackPanel { Orientation = Orientation.Horizontal, Children = { keyCap, tryLabel } };
            tryKey.Height = 26;
            tryKey.Padding = new Thickness(5, 1, 5, 1);
            DockPanel.SetDock(tryKey, Dock.Right);
            var details = new DockPanel { Margin = new Thickness(0, 2, 0, 0), Children = { tryKey, previewCoat } };
            previewCoat.TextTrimming = TextTrimming.CharacterEllipsis;
            identity.Margin = new Thickness(9, 5, 9, 6);
            identity.Children.Add(headline);
            StyleInput(previewNameInput, "装扮昵称");
            previewNameInput.KeyDown += delegate(object sender, KeyEventArgs e) {
                if (e.Key == Key.Enter) { SavePreviewName(); e.Handled = true; }
            };
            var edit = new DockPanel();
            var save = ActionButton("保存", Accent, SavePreviewName);
            var cancel = ActionButton("取消", CardBg, CancelPreviewRename);
            DockPanel.SetDock(save, Dock.Right);
            DockPanel.SetDock(cancel, Dock.Right);
            edit.Children.Add(save);
            edit.Children.Add(cancel);
            edit.Children.Add(previewNameInput);
            previewNameEditor.Children.Add(edit);
            nameError.TextWrapping = TextWrapping.Wrap;
            previewNameEditor.Children.Add(nameError);
            previewNameEditor.Visibility = Visibility.Collapsed;
            identity.Children.Add(previewNameEditor);
            identity.Children.Add(details);
            var card = new Border { Background = CardBg, BorderBrush = Line, BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10), Child = new StackPanel { Children = { stage, identity } } };
            return card;
        }

        private static void StyleInput(TextBox input, string name)
        {
            input.Foreground = Ink;
            input.Background = CardBg;
            input.BorderBrush = Line;
            input.BorderThickness = new Thickness(1);
            input.Padding = new Thickness(7, 3, 7, 3);
            input.FontSize = 14;
            input.MinHeight = 32;
            input.VerticalContentAlignment = VerticalAlignment.Center;
            AutomationProperties.SetName(input, name);
        }

        private void CancelPreviewRename() { previewNameEditor.Visibility = Visibility.Collapsed; }

        private void SavePreviewName()
        {
            string error;
            if (owner.TrySetNickname(previewNameInput.Text, out error)) { CancelPreviewRename(); RefreshPreview(); }
            else { nameError.Text = error; nameError.Visibility = Visibility.Visible; previewNameInput.Focus(); }
        }

        private UIElement BuildSignEditor()
        {
            var rows = new StackPanel();
            var header = new DockPanel();
            DockPanel.SetDock(signCount, Dock.Right);
            header.Children.Add(signCount);
            header.Children.Add(Heading("告示牌文字"));
            rows.Children.Add(header);
            StyleInput(signInput, "告示牌文字");
            signInput.Margin = new Thickness(0, 11, 0, 6);
            signInput.Text = draftPreview = owner.SignText;
            rows.Children.Add(signInput);
            signMessage.TextWrapping = TextWrapping.Wrap;
            signMessage.Visibility = Visibility.Collapsed;
            rows.Children.Add(signMessage);
            var buttons = new WrapPanel { Margin = new Thickness(0, 6, 0, 0) };
            saveSign = ActionButton("保存牌子", Accent, SaveSignDraft);
            AutomationProperties.SetAutomationId(saveSign, "save-sign");
            var clear = ActionButton("清空", CardBg, delegate { signInput.Clear(); signInput.Focus(); });
            clear.Margin = new Thickness(5, 0, 0, 0);
            buttons.Children.Add(saveSign);
            buttons.Children.Add(clear);
            rows.Children.Add(buttons);
            signInput.TextChanged += delegate { RefreshSignDraft(); RefreshPreview(); };
            signInput.KeyDown += delegate(object sender, KeyEventArgs e) {
                if (e.Key == Key.Enter) { if (saveSign.IsEnabled) SaveSignDraft(); e.Handled = true; }
            };
            noticeTimer.Tick += delegate { noticeTimer.Stop(); signMessage.Visibility = Visibility.Collapsed; };
            RefreshSignDraft();
            publicSignEditor = new Expander { Header = "房间告示", Content = rows, Margin = new Thickness(0, 10, 0, 0) };
            publicSignEditor.Expanded += delegate { RefreshPreview(); };
            publicSignEditor.Collapsed += delegate { RefreshPreview(); };
            var editor = BuildTodoEditor();
            editor.Children.Add(publicSignEditor);
            return CardFrame(editor);
        }

        private void RefreshSignDraft()
        {
            noticeTimer.Stop();
            string raw = signInput.Text.Trim(), normalized;
            int count = 0;
            for (int i = 0; i < raw.Length; i++) if (!char.IsLowSurrogate(raw[i])) count++;
            signCount.Text = count + " / " + PetText.SignLimit;
            bool valid = PetText.TryNormalize(raw, PetText.SignLimit, out normalized);
            if (valid) draftPreview = normalized;
            signCount.Foreground = valid ? Muted : Danger;
            signMessage.Text = valid ? "" : (count > PetText.SignLimit ? "最多可写 24 个字符。" : "请输入单行可见文字。");
            signMessage.Foreground = Danger;
            signMessage.Visibility = valid ? Visibility.Collapsed : Visibility.Visible;
            saveSign.IsEnabled = valid;
            saveSign.Opacity = valid ? 1 : 0.55;
            UpdateSignButton();
        }

        private void UpdateSignButton()
        {
            bool empty = string.IsNullOrWhiteSpace(signInput.Text);
            string title = owner.Todos.Current != null ? (empty ? "清除房间告示" : "保存房间告示")
                : empty ? "收起牌子" : owner.Network.Enabled ? "保存并同步到房间" : "保存牌子";
            ((TextBlock)saveSign.Content).Text = title;
            AutomationProperties.SetName(saveSign, title);
        }

        private void SaveSignDraft()
        {
            string error;
            bool saved = owner.TrySetSignText(signInput.Text, out error);
            if (saved) { signInput.Text = owner.SignText; RefreshPreview(); }
            signMessage.Foreground = saved ? Sage : Danger;
            signMessage.Text = saved ? (owner.SignText.Length == 0 ? "已清空房间告示" : "已保存") : error;
            signMessage.Visibility = Visibility.Visible;
            if (saved) { noticeTimer.Stop(); noticeTimer.Start(); }
        }

        private void RefreshPreview()
        {
            if (sceneBox == null) return;
            bool desktop = currentPage == "桌面";
            bool sign = currentPage == "装扮" && currentSection == "告示牌";
            previewScene.Skin = owner.ActiveSkin;
            previewScene.Accessories = owner.Accessories;
            previewScene.Desk = owner.ActiveDeskSkin;
            previewScene.ShowKeyLabels = owner.LabelsVisible;
            previewScene.SignText = sign && publicSignEditor.IsExpanded ? draftPreview : owner.DisplaySign;
            previewName.Text = string.IsNullOrEmpty(owner.Nickname) ? owner.ActiveSkin.Name : owner.Nickname;
            previewName.ToolTip = previewName.Text;
            previewCoat.Text = owner.ActiveSkin.Group + " · " + owner.ActiveSkin.Name + "  /  " + owner.ActiveDeskSkin.Name;
            identity.Visibility = currentPage == "装扮" && currentSection == "毛色" ? Visibility.Visible : Visibility.Collapsed;
            previewCoat.ToolTip = previewCoat.Text;
            bool hidden = desktop && (owner.Opacity <= 0 || owner.SizePercent <= 0);
            restore.Visibility = hidden ? Visibility.Visible : Visibility.Collapsed;
            sceneBox.Visibility = hidden ? Visibility.Hidden : Visibility.Visible;
            var visibleScene = !hidden && (currentPage == "装扮" || desktop) ? previewScene : null;
            if (sceneBox.Child != visibleScene) sceneBox.Child = visibleScene;
            sceneBox.Opacity = desktop ? owner.Opacity : 1;
            double available = stage.Height;
            if (!double.IsNaN(available))
                sceneBox.Height = available * (desktop ? owner.SizePercent / 100 : (sign ? 0.83 : 0.94));
            UpdateSignButton();
        }

        private sealed class GardenBackdrop : FrameworkElement
        {
            private readonly ImageSource window = PixelPetScene.Sprite("garden-window.png");
            private readonly Brush sky = new LinearGradientBrush(Color.FromRgb(180, 238, 238), Color.FromRgb(250, 249, 204), 12);
            private readonly Brush wood = new LinearGradientBrush(Color.FromRgb(255, 221, 157), Color.FromRgb(255, 240, 199), 90);
            private readonly Brush light = new SolidColorBrush(Color.FromArgb(82, 255, 253, 218));
            private readonly Pen grain = new Pen(new SolidColorBrush(Color.FromArgb(74, 227, 165, 88)), 1);

            public GardenBackdrop() { RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); }

            protected override void OnRender(DrawingContext dc)
            {
                double w = ActualWidth, h = ActualHeight, deskY = Math.Round(h * 0.71);
                if (w < 1 || h < 1) return;
                dc.DrawRectangle(sky, null, new Rect(0, 0, w, h));
                foreach (double start in new[] { 0.67, 0.91 })
                {
                    var ray = new StreamGeometry();
                    double left = w * start, width = w * (start < 0.8 ? 0.15 : 0.055);
                    using (var path = ray.Open())
                    {
                        path.BeginFigure(new Point(left, 0), true, true);
                        path.LineTo(new Point(left + width, 0), true, false);
                        path.LineTo(new Point(left + width - h * 0.64, deskY), true, false);
                        path.LineTo(new Point(left - h * 0.64, deskY), true, false);
                    }
                    dc.DrawGeometry(light, null, ray);
                }
                dc.DrawRectangle(wood, null, new Rect(0, deskY, w, h - deskY));
                dc.DrawRectangle(BrushFrom(231, 185, 108), null, new Rect(0, deskY, w, 3));
                for (double y = deskY + 19; y < h; y += 17) dc.DrawLine(grain, new Point(0, y), new Point(w, y));
                double art = Math.Min(99, Math.Min(w * 0.33, h * 0.54));
                dc.DrawImage(window, new Rect(Math.Round(w * 0.065), Math.Round(h * 0.10), art, art * 45 / 77));
            }
        }
    }
}
