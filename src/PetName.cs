using System;
using System.Globalization;
using System.Text;

namespace WheekKeys
{
    internal static class PetName
    {
        public static bool TryNormalize(string input, out string name) { return PetText.TryNormalize(input, 16, out name); }
        public static bool TryDecode(string encoded, out string name) { return PetText.TryDecode(encoded, 16, out name); }
        public static string Encode(string name) { return PetText.Encode(name); }
    }

    internal static class PetText
    {
        internal const int SignLimit = 24;
        internal const int SignPacketLimit = 37 + (SignLimit * 4 + 2) / 3 * 4;
        private static readonly UTF8Encoding Utf8 = new UTF8Encoding(false, true);

        public static bool TryNormalize(string input, int limit, out string text)
        {
            text = null;
            if (input == null) return false;
            string value = input.Trim();
            int scalars = 0;
            for (int i = 0; i < value.Length; i++)
            {
                char c = value[i];
                if (Char.IsLowSurrogate(c)) return false;
                if (Char.IsHighSurrogate(c) && (i + 1 >= value.Length || !Char.IsLowSurrogate(value[i + 1]))) return false;
                UnicodeCategory category = CharUnicodeInfo.GetUnicodeCategory(value, i);
                if (category == UnicodeCategory.Control || category == UnicodeCategory.LineSeparator ||
                    category == UnicodeCategory.ParagraphSeparator || c == '\u061c' || c == '\u200e' || c == '\u200f' ||
                    (c >= '\u202a' && c <= '\u202e') || (c >= '\u2066' && c <= '\u2069')) return false;
                if (++scalars > limit) return false;
                if (Char.IsHighSurrogate(c)) i++;
            }
            text = value;
            return true;
        }

        public static string Encode(string text)
        {
            return Convert.ToBase64String(Utf8.GetBytes(text));
        }

        public static bool TryDecode(string encoded, int limit, out string text)
        {
            text = null;
            if (encoded.Length > (limit * 4 + 2) / 3 * 4) return false;
            try
            {
                byte[] bytes = Convert.FromBase64String(encoded);
                if (bytes.Length > limit * 4 || Convert.ToBase64String(bytes) != encoded) return false;
                string decoded = Utf8.GetString(bytes);
                string normalized;
                if (!TryNormalize(decoded, limit, out normalized) || normalized != decoded) return false;
                text = decoded;
                return true;
            }
            catch (FormatException) { return false; }
            catch (DecoderFallbackException) { return false; }
        }
    }
}
