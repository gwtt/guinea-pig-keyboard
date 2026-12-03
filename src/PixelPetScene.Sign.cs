using System;
using System.Globalization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace WheekKeys
{
    internal sealed partial class PixelPetScene
    {
        private string signText = "";
        private DrawingGroup signDrawing;

        internal bool ContainsSign(Point point) { return signDrawing != null && signDrawing.Bounds.Contains(point); }

        internal string SignText
        {
            get { return signText; }
            set
            {
                if (signText == value) return;
                signText = value;
                signDrawing = value.Length == 0 ? null : DrawSign(value);
                Width = signDrawing == null ? SceneWidth : Math.Max(SceneWidth, Math.Ceiling(signDrawing.Bounds.Right + 5));
                InvalidateVisual();
            }
        }

        private static readonly Lazy<BitmapSource[,]> SignTiles = new Lazy<BitmapSource[,]>(LoadSignTiles);

        private static BitmapSource[,] LoadSignTiles()
        {
            BitmapSource image = Sprite("carrot-lamp-frame.png");
            int[] xs = { 0, 20, image.PixelWidth - 18, image.PixelWidth };
            int[] ys = { 0, 14, image.PixelHeight - 8, image.PixelHeight };
            var tiles = new BitmapSource[3, 3];
            for (int y = 0; y < 3; y++)
                for (int x = 0; x < 3; x++)
                {
                    var tile = new CroppedBitmap(image, new Int32Rect(xs[x], ys[y], xs[x + 1] - xs[x], ys[y + 1] - ys[y]));
                    tile.Freeze();
                    tiles[y, x] = tile;
                }
            return tiles;
        }

        private static DrawingGroup DrawSign(string value)
        {
            var face = new Typeface(new FontFamily("Microsoft YaHei UI, Segoe UI Emoji"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal);
            var caption = new FormattedText(value, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, face, 22, Paint(89, 55, 34), 1);
            double textWidth = Math.Max(35, Math.Min(208, Math.Ceiling(caption.WidthIncludingTrailingWhitespace) + 1));
            caption.MaxTextWidth = textWidth;
            caption.TextAlignment = TextAlignment.Center;
            double height = Math.Max(58, Math.Ceiling(caption.Height) + 32);
            var plate = new Rect(399, 269 - height, Math.Max(146, textWidth + 60), height);
            double[] xs = { plate.Left, plate.Left + 32, plate.Right - 28, plate.Right };
            double[] ys = { plate.Top, plate.Top + 22, plate.Bottom - 13, plate.Bottom };
            var drawing = new DrawingGroup();
            using (DrawingContext dc = drawing.Open())
            {
                double center = Math.Round(plate.Left + plate.Width / 2);
                dc.DrawRectangle(Paint(48, 103, 76), null, new Rect(center - 4, plate.Bottom - 4, 8, 16));
                dc.DrawRectangle(Paint(80, 154, 108), null, new Rect(center - 14, 279, 28, 5));
                for (int y = 0; y < 3; y++)
                    for (int x = 0; x < 3; x++)
                        dc.DrawImage(SignTiles.Value[y, x], new Rect(xs[x], ys[y], xs[x + 1] - xs[x], ys[y + 1] - ys[y]));
                dc.DrawText(caption, new Point(xs[1] + (xs[2] - xs[1] - textWidth) / 2, plate.Top + 7 + (plate.Height - caption.Height) / 2));
            }
            drawing.Freeze();
            return drawing;
        }
    }
}
