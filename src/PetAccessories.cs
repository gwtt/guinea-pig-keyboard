using System;
using System.Globalization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace WheekKeys
{
    [Flags]
    internal enum PetAccessories { None = 0, Sunglasses = 1, Headphones = 2 }

    internal static class PetAccessoryCode
    {
        public static string Encode(this PetAccessories accessories)
        {
            return ((int)accessories).ToString(CultureInfo.InvariantCulture);
        }

        public static bool TryParse(string value, out PetAccessories accessories)
        {
            accessories = PetAccessories.None;
            if (value == null || value.Length != 1 || value[0] < '0' || value[0] > '3') return false;
            accessories = (PetAccessories)(value[0] - '0');
            return true;
        }
    }

    internal static class AccessoryArt
    {
        private static readonly BitmapSource FrontGlasses = PixelPetScene.Sprite("accessory-front-sunglasses.png");
        private static readonly BitmapSource FrontHeadphones = PixelPetScene.Sprite("accessory-front-headphones.png");
        private static readonly BitmapSource SideGlasses = PixelPetScene.Sprite("accessory-side-sunglasses.png");
        private static readonly BitmapSource SideHeadphones = PixelPetScene.Sprite("accessory-side-headphones.png");

        public static void Draw(DrawingContext dc, PetAccessories accessories, bool profile, Rect frame)
        {
            if ((accessories & PetAccessories.Sunglasses) != 0)
                dc.DrawImage(profile ? SideGlasses : FrontGlasses, frame);
            if ((accessories & PetAccessories.Headphones) != 0)
                dc.DrawImage(profile ? SideHeadphones : FrontHeadphones, frame);
        }
    }
}
