using System;
using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace WheekKeys
{
    internal sealed partial class PixelPetScene
    {
        private string signText = "";
        private DrawingGroup signDrawing;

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

        private static DrawingGroup DrawSign(string value)
        {
            var face = new Typeface(new FontFamily("Microsoft YaHei UI, Segoe UI Emoji"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
            var caption = new FormattedText(value, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, face, 26, Paint(255, 226, 246), 1);
            Rect plate = new Rect(337, 114, Math.Max(68, Math.Ceiling(caption.Width) + 30), Math.Max(49, Math.Ceiling(caption.Height) + 12));
            var drawing = new DrawingGroup();
            using (DrawingContext dc = drawing.Open())
            {
                double center = plate.Left + plate.Width / 2;
                Brush metal = Paint(65, 56, 83);
                dc.DrawRoundedRectangle(metal, null, new Rect(center - 4, plate.Bottom - 2, 8, 33), 2, 2);
                dc.DrawRoundedRectangle(metal, null, new Rect(center - 21, plate.Bottom + 26, 42, 6), 3, 3);
                dc.DrawRoundedRectangle(Paint(35, 27, 53), new Pen(new SolidColorBrush(Color.FromArgb(60, 68, 240, 225)), 9), plate, 9, 9);
                dc.DrawRoundedRectangle(null, new Pen(Paint(125, 250, 232), 2.2), plate, 9, 9);
                Point origin = new Point(center - caption.Width / 2, plate.Top + (plate.Height - caption.Height) / 2);
                dc.PushOpacity(0.42);
                dc.DrawGeometry(null, new Pen(Paint(255, 91, 185), 3.5), caption.BuildGeometry(origin));
                dc.Pop();
                dc.DrawText(caption, origin);
            }
            drawing.Freeze();
            return drawing;
        }
    }
}
