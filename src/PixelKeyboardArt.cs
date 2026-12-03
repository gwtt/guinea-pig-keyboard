using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace WheekKeys
{
    internal static class PixelKeyboardArt
    {
        private static readonly Rect KeyboardBounds = new Rect(64, 199, 318, 88);

        private sealed class KeySpec
        {
            public readonly Int32Rect Pixels;
            public readonly Point Center;
            public readonly Rect Bounds;

            public KeySpec(KeyboardArt.Key key, double sx, double sy)
            {
                Pixels = key.Pixels;
                Bounds = new Rect(KeyboardBounds.X + Pixels.X * sx, KeyboardBounds.Y + Pixels.Y * sy,
                                  Pixels.Width * sx, Pixels.Height * sy);
                Center = new Point(KeyboardBounds.X + (key.LabelX + 0.5) * sx,
                                   Bounds.Y + Bounds.Height / 2);
            }
        }

        private sealed class ThemeAtlas
        {
            public readonly BitmapSource Resting;
            public readonly Dictionary<Int32Rect, BitmapSource> Pressed = new Dictionary<Int32Rect, BitmapSource>();

            public ThemeAtlas(string resourceName)
            {
                BitmapSource atlas = PixelPetScene.LoadSprite(resourceName);
                int frameHeight = atlas.PixelHeight / 2;
                Resting = Crop(atlas, new Int32Rect(0, 0, atlas.PixelWidth, frameHeight));
                foreach (KeySpec spec in Lookup.Values)
                {
                    Int32Rect pixels = spec.Pixels;
                    if (!Pressed.ContainsKey(pixels))
                        Pressed.Add(pixels, Crop(atlas, new Int32Rect(pixels.X, frameHeight + pixels.Y, pixels.Width, pixels.Height)));
                }
            }

            private static BitmapSource Crop(BitmapSource atlas, Int32Rect pixels)
            {
                var image = new CroppedBitmap(atlas, pixels);
                image.Freeze();
                return image;
            }
        }

        private static readonly Dictionary<int, KeySpec> Lookup = new Dictionary<int, KeySpec>();
        private static readonly Dictionary<string, ThemeAtlas> Themes = new Dictionary<string, ThemeAtlas>();
        private static readonly Dictionary<string, BitmapSource> Mice = new Dictionary<string, BitmapSource>();

        static PixelKeyboardArt()
        {
            BitmapSource atlas = PixelPetScene.Sprite("keyboard.png");
            double sx = KeyboardBounds.Width / atlas.PixelWidth;
            double sy = KeyboardBounds.Height / (atlas.PixelHeight / 2);
            foreach (KeyboardArt.Key key in KeyboardArt.Keys)
                Lookup.Add(key.Scan, new KeySpec(key, sx, sy));
            Lookup.Add(0x29, Lookup[1]);
            Lookup.Add(0x11c, Lookup[28]);
        }

        private static ThemeAtlas GetAtlas(DeskSkin desk)
        {
            desk = desk ?? DeskSkin.Default;
            ThemeAtlas atlas;
            if (!Themes.TryGetValue(desk.Id, out atlas))
            {
                atlas = new ThemeAtlas(desk.PixelKeyboardResource);
                Themes[desk.Id] = atlas;
            }
            return atlas;
        }

        public static BitmapSource MouseSprite(DeskSkin desk)
        {
            desk = desk ?? DeskSkin.Default;
            BitmapSource mouse;
            if (!Mice.TryGetValue(desk.Id, out mouse))
            {
                mouse = PixelPetScene.LoadSprite(desk.PixelMouseResource);
                Mice[desk.Id] = mouse;
            }
            return mouse;
        }

        private static KeySpec FindKey(int scan, bool right)
        {
            KeySpec key;
            return scan != 0 && Lookup.TryGetValue(scan, out key) ? key : Lookup[right ? 36 : 33];
        }

        public static bool IsRight(int scan) { return KeyboardArt.IsRight(scan); }
        public static string Label(int scan) { return KeyboardArt.Label(scan); }
        public static Point Target(int scan, bool right) { return FindKey(scan, right).Center; }

        public static void Draw(DrawingContext dc, int leftScan, double leftAmount, int rightScan, double rightAmount)
        {
            Draw(dc, DeskSkin.Default, leftScan, leftAmount, rightScan, rightAmount);
        }

        public static void Draw(DrawingContext dc, DeskSkin desk, int leftScan, double leftAmount, int rightScan, double rightAmount)
        {
            ThemeAtlas atlas = GetAtlas(desk);
            dc.DrawImage(atlas.Resting, KeyboardBounds);
            KeySpec leftKey = FindKey(leftScan, false);
            KeySpec rightKey = FindKey(rightScan, true);
            if (leftAmount > 0.25) dc.DrawImage(atlas.Pressed[leftKey.Pixels], leftKey.Bounds);
            if (rightAmount > 0.25 && (rightKey.Pixels != leftKey.Pixels || leftAmount <= 0.25))
                dc.DrawImage(atlas.Pressed[rightKey.Pixels], rightKey.Bounds);
        }

        public static void DrawPressed(DrawingContext dc, DeskSkin desk, int scan, double amount, bool right)
        {
            if (amount <= 0.25) return;
            ThemeAtlas atlas = GetAtlas(desk);
            KeySpec key = FindKey(scan, right);
            dc.DrawImage(atlas.Pressed[key.Pixels], key.Bounds);
        }
    }
}
