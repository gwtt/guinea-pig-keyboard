using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using Drawing = System.Drawing;

namespace WheekKeys
{
    internal sealed class FriendDesktop : IDisposable
    {
        private readonly Window owner;
        private readonly FrameworkElement viewport;
        private readonly Dictionary<string, FriendWindow> windows = new Dictionary<string, FriendWindow>();
        private double lastSlotWidth, lastOwnerWidth, lastOwnerLeft, lastOwnerTop;
        private bool disposed;

        public FriendDesktop(Window owner) : this(owner, null) { }

        public FriendDesktop(Window owner, FrameworkElement viewport)
        {
            if (owner == null) throw new ArgumentNullException("owner");
            this.owner = owner;
            this.viewport = viewport;
            (viewport ?? owner).IsVisibleChanged += OwnerVisibilityChanged;
        }

        public void Update(LocalPeers network, double now, bool clickThrough, bool showLabels)
        {
            Update(network, now, clickThrough, showLabels, false);
        }

        internal void Update(LocalPeers network, double now, bool clickThrough, bool showLabels, bool altBypass)
        {
            if (disposed) return;
            foreach (string id in windows.Keys.Where(x => network == null || !network.Members.ContainsKey(x)).ToArray())
            { windows[id].Close(); windows.Remove(id); }
            if (network == null) return;
            bool visible = OwnerDisplaysPets;
            bool added = false;
            double slotWidth = 0;
            foreach (var pair in network.Members)
            {
                FriendWindow view;
                if (windows.TryGetValue(pair.Key, out view) && view.IsClosed) windows.Remove(pair.Key);
                if (!windows.TryGetValue(pair.Key, out view))
                {
                    int slot = 0;
                    while (windows.Values.Any(w => w.Slot == slot)) slot++;
                    string id = pair.Key;
                    windows.Add(id, view = new FriendWindow(owner, viewport, slot,
                        delegate(string kind, double when) { return network.TrySendInteraction(id, kind, when); }));
                    added = true;
                }
                view.SetPointerMode(clickThrough, altBypass);
                view.Update(pair.Value, now, showLabels, visible);
                slotWidth = Math.Max(slotWidth, view.Width);
            }
            bool arrange = added || slotWidth != lastSlotWidth || owner.Width != lastOwnerWidth ||
                owner.Left != lastOwnerLeft || owner.Top != lastOwnerTop;
            foreach (FriendWindow view in windows.Values)
            {
                if (arrange) view.PlaceNear(owner, slotWidth);
                view.SetOwnerVisible(visible);
            }
            lastSlotWidth = slotWidth;
            lastOwnerWidth = owner.Width;
            lastOwnerLeft = owner.Left;
            lastOwnerTop = owner.Top;
        }

        internal void SetPointerMode(bool clickThrough, bool altBypass)
        {
            foreach (FriendWindow view in windows.Values)
                if (!view.IsClosed) view.SetPointerMode(clickThrough, altBypass);
        }

        internal void ShowInteraction(string peerId, string kind)
        {
            FriendWindow view;
            if (windows.TryGetValue(peerId, out view) && !view.IsClosed) view.ShowInteraction(kind);
        }

        private bool OwnerDisplaysPets { get { return owner.Opacity > 0 && (viewport ?? owner).IsVisible; } }

        private void OwnerVisibilityChanged(object sender, DependencyPropertyChangedEventArgs e)
        { foreach (FriendWindow view in windows.Values) view.SetOwnerVisible(OwnerDisplaysPets); }

        public void Dispose()
        {
            if (disposed) return;
            disposed = true;
            (viewport ?? owner).IsVisibleChanged -= OwnerVisibilityChanged;
            foreach (FriendWindow view in windows.Values) view.Close();
            windows.Clear();
        }

        private sealed class FriendWindow
        {
            private const int ExStyle = -20, Transparent = 0x20, Tool = 0x80, NoActivate = 0x08000000;
            private const double LabelHeadroom = 14;
            [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLong")] private static extern int GetWindowLong(IntPtr hwnd, int index);
            [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="SetWindowLong")] private static extern int SetWindowLong(IntPtr hwnd, int index, int value);
            private readonly Window window;
            private readonly FrameworkElement viewport;
            private readonly Viewbox box;
            private readonly Grid panel;
            private readonly PixelPetScene scene;
            private readonly TextBlock label;
            private readonly TranslateTransform labelPosition = new TranslateTransform();
            private readonly WindowPlacement placement;
            private readonly PetWindowOverlay overlay;
            private readonly Func<string, double, bool> send;
            private bool through, altHint, nextPoke = true;
            private double now;
            private Point? automaticPosition;
            private double headroom = LabelHeadroom;
            public double Width { get { return window.Width; } }
            public readonly int Slot;
            public bool IsClosed { get; private set; }

            public FriendWindow(Window owner, FrameworkElement viewport, int slot, Func<string, double, bool> send)
            {
                this.viewport = viewport;
                this.send = send;
                Slot = slot;
                scene = new PixelPetScene(false);
                scene.ShowKeyLabels = true;
                box = new Viewbox { Stretch = Stretch.Uniform, VerticalAlignment = VerticalAlignment.Bottom, Child = scene };
                label = new TextBlock { Foreground = Brushes.White, Background = new SolidColorBrush(Color.FromArgb(190, 50, 38, 26)),
                    FontSize = 12, Padding = new Thickness(8, 3, 8, 3), HorizontalAlignment = HorizontalAlignment.Left,
                    VerticalAlignment = VerticalAlignment.Top, TextTrimming = TextTrimming.CharacterEllipsis,
                    TextAlignment = TextAlignment.Center, RenderTransform = labelPosition };
                panel = new Grid { Children = { box, label } };
                overlay = new PetWindowOverlay(panel, scene, 30);
                window = new Window { Owner = owner, Width = Math.Max(180, owner.Width), Height = Math.Max(150, owner.Width * 308.0 / 400.0 + LabelHeadroom),
                    WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, Topmost = true,
                    ShowInTaskbar = false, ShowActivated = false, ResizeMode = ResizeMode.NoResize, Content = panel };
                window.SetBinding(Window.OpacityProperty, new System.Windows.Data.Binding("Opacity") { Source = owner });
                placement = new WindowPlacement(window, null, Interact);
                scene.HeadPositionChanged += PositionLabel;
                window.LayoutUpdated += WindowLayoutUpdated;
                window.SourceInitialized += delegate { ApplyStyles(); };
                window.Closed += delegate { IsClosed = true; window.LayoutUpdated -= WindowLayoutUpdated; };
                window.MouseRightButtonUp += delegate(object sender, MouseButtonEventArgs e)
                {
                    PetWindow pet = owner as PetWindow;
                    if (pet == null) return;
                    Point point = window.PointToScreen(e.GetPosition(window));
                    pet.OpenSettings(new Drawing.Point((int)point.X, (int)point.Y));
                    e.Handled = true;
                };
            }

            private bool Interact()
            {
                string kind = scene.IsDozing || nextPoke ? "poke" : "feed";
                if (send(kind, now))
                {
                    nextPoke = kind != "poke";
                    ShowInteraction(kind);
                }
                else
                {
                    scene.MoveMouse(0.05, 0);
                    overlay.Show("互动暂未发送");
                }
                return true;
            }

            internal void ShowInteraction(string kind)
            {
                scene.TriggerHop();
                overlay.Show(kind == "feed" ? "送出一片草叶 ☘" : "轻轻戳了一下 ♡");
            }

            private bool AtAutomaticPosition()
            {
                return !automaticPosition.HasValue || (Math.Abs(window.Left - automaticPosition.Value.X) < 1 &&
                    Math.Abs(window.Top - automaticPosition.Value.Y) < 1);
            }

            public void PlaceNear(Window owner, double slotWidth)
            {
                if (!AtAutomaticPosition()) return;
                Rect area = WindowPlacement.WorkArea(owner);
                double step = slotWidth + 12;
                int leftSlots = Math.Max(0, (int)((owner.Left - area.Left) / step));
                double left = Slot < leftSlots ? owner.Left - step * (Slot + 1) :
                    owner.Left + owner.Width + 12 + step * (Slot - leftSlots);
                double top = owner.Top - headroom;
                if (left + slotWidth > area.Right)
                {
                    int columns = Math.Max(1, (int)(area.Width / step));
                    int rightSlots = Math.Max(0, (int)((area.Right - owner.Left - owner.Width) / step));
                    int index = Math.Max(0, Slot - leftSlots - rightSlots);
                    left = area.Left + (index % columns) * step;
                    double row = (index / columns + 1) * (window.Height + 10);
                    top += top - row >= area.Top ? -row : row;
                }
                bool ignored;
                Point position = WindowPlacement.Calculate(new Rect(left, top, window.Width, window.Height), area, area, false, false, out ignored);
                window.Left = position.X;
                window.Top = position.Y;
                automaticPosition = position;
            }

            private void ApplyStyles()
            {
                HwndSource source = PresentationSource.FromVisual(window) as HwndSource;
                if (source == null) return;
                int style = GetWindowLong(source.Handle, ExStyle) | Tool | NoActivate;
                SetWindowLong(source.Handle, ExStyle, through ? style | Transparent : style & ~Transparent);
            }

            internal void SetPointerMode(bool clickThrough, bool altBypass)
            {
                bool nextThrough = window.Owner.Opacity == 0 || (clickThrough && !altBypass);
                bool nextHint = window.Owner.Opacity > 0 && clickThrough && altBypass;
                if (through == nextThrough && altHint == nextHint) return;
                through = nextThrough;
                altHint = nextHint;
                if (through) placement.StopDrag();
                overlay.SetAltHint(altHint);
                ApplyStyles();
            }

            public void Update(LocalPeers.Peer peer, double now, bool showLabels, bool visible)
            {
                this.now = now;
                scene.Skin = peer.Skin;
                scene.SignText = peer.SignText;
                scene.Accessories = peer.Accessories;
                if (scene.ShowKeyLabels != showLabels) scene.ShowKeyLabels = showLabels;
                MatchSize();
                LocalPeers.PeerAction action;
                if (!visible) peer.ClearActions();
                else if (peer.TryTakeAction(now, out action))
                {
                    if (action.Kind == 'k')
                        scene.PressKey(String.IsNullOrEmpty(PixelKeyboardArt.Label(action.Scan)) ? LocalPeers.AnonymousKeyScan : action.Scan);
                    else scene.ClickMouse(action.Kind == 'r');
                }
                string name = String.IsNullOrEmpty(peer.Nickname) ? peer.Skin.Name : peer.Nickname;
                label.Text = name;
                if (!peer.SupportsActivity) label.Text += " · 旧版 · 仅外观";
                else if (!peer.SharingActivity) label.Text += " · 已暂停动作";
                label.ToolTip = name + " · " + peer.Skin.Name;
                window.Title = "联机伙伴 · " + name;
            }
            private void WindowLayoutUpdated(object sender, EventArgs e)
            {
                if (!window.IsVisible) return;
                MatchSize();
                PositionLabel();
            }

            private void MatchSize()
            {
                double width = viewport != null && viewport.ActualWidth > 0 ? viewport.ActualWidth : window.Owner.Width;
                double height = viewport != null && viewport.ActualHeight > 0 ? viewport.ActualHeight : window.Owner.Height;
                Viewbox ownerBox = viewport as Viewbox;
                PixelPetScene ownerScene = ownerBox == null ? null : ownerBox.Child as PixelPetScene;
                width *= scene.Width / (ownerScene == null ? PixelPetScene.SceneWidth : ownerScene.Width);
                double neededHeadroom = Math.Max(LabelHeadroom, label.ActualHeight + 4);
                if (box.Width == width && box.Height == height && headroom == neededHeadroom) return;
                headroom = neededHeadroom;
                box.Width = width;
                box.Height = height;
                bool automatic = automaticPosition.HasValue && AtAutomaticPosition();
                placement.Resize(width, height + headroom);
                if (automatic) automaticPosition = new Point(window.Left, window.Top);
                PositionLabel();
            }

            private void PositionLabel()
            {
                if (!scene.IsDescendantOf(panel) || panel.ActualWidth <= 0 || panel.ActualHeight <= 0 ||
                    scene.ActualWidth <= 0 || scene.ActualHeight <= 0) return;
                GeneralTransform transform = scene.TransformToAncestor(panel);
                Point head = transform.Transform(scene.HeadTop);
                Point origin = transform.Transform(new Point());
                Point petRight = transform.Transform(new Point(PixelPetScene.SceneWidth, 0));
                double maxWidth = Math.Max(0, Math.Min(panel.ActualWidth, petRight.X - origin.X));
                if (label.MaxWidth != maxWidth) label.MaxWidth = maxWidth;
                double x = Math.Max(0, Math.Min(panel.ActualWidth - label.ActualWidth, head.X - label.ActualWidth / 2));
                double y = Math.Max(0, head.Y - label.ActualHeight - 4);
                if (labelPosition.X != x) labelPosition.X = x;
                if (labelPosition.Y != y) labelPosition.Y = y;
            }

            public void SetOwnerVisible(bool visible) { if (IsClosed) return; if (visible && !window.IsVisible) window.Show(); else if (!visible && window.IsVisible) window.Hide(); }
            public void Close() { if (!IsClosed) window.Close(); }
        }
    }

    internal sealed partial class PixelPetScene
    {
        internal bool IsDozing { get { return sleep.Progress(clock.Elapsed.TotalMilliseconds) > 0; } }
    }
}
