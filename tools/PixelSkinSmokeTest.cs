using System;
using System.Collections;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Threading;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;

internal static class PixelSkinSmokeTest
{
    [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr handle, int index);
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length != 1) { Console.Error.WriteLine("Usage: PixelSkinSmokeTest.exe WheekKeys.exe"); return 2; }
        string exe = Path.GetFullPath(args[0]);
        string profileDirectory = Path.Combine(Path.GetTempPath(), "wheek-ui-check-" + Guid.NewGuid().ToString("N"));
        string profile = Path.Combine(profileDirectory, "settings.txt");
        Assembly assembly = Assembly.LoadFile(exe);
        Type windowType = assembly.GetType("WheekKeys.PetWindow", true);
        Type skinType = assembly.GetType("WheekKeys.PetSkin", true);
        windowType.GetField("DataDirectory", BindingFlags.Static | BindingFlags.NonPublic).SetValue(null, profileDirectory);
        object owner = Activator.CreateInstance(windowType, true);
        Window settings = null;
        try
        {
            Check(((Window)owner).Width == 186 && ((Window)owner).Opacity == 1, "fresh profile starts at 60 percent size and 100 percent opacity");
            Directory.CreateDirectory(profileDirectory);
            File.WriteAllLines(profile, new[] { "111", "222", "330", "False", "True", "gold-white", "True", "12345", "6789", "测试豚鼠" });
            MethodInfo restore = windowType.GetMethod("RestoreSettings", BindingFlags.Instance | BindingFlags.NonPublic);
            restore.Invoke(owner, null);
            Check(Convert.ToDouble(windowType.GetProperty("Left").GetValue(owner, null)) == 111, "left");
            Check(Convert.ToDouble(windowType.GetProperty("Top").GetValue(owner, null)) == 222, "top");
            Check(((Window)owner).Width == 310, "legacy size is capped at 100 percent");
            Check(!(bool)windowType.GetProperty("LabelsVisible", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null), "labels");
            Check((bool)windowType.GetProperty("MouseClickThrough", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null), "through");
            Check(Convert.ToInt64(windowType.GetProperty("KeyCount", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null)) == 12345, "key count");
            Check(Convert.ToInt64(windowType.GetProperty("ClickCount", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null)) == 6789, "click count");
            Check((string)windowType.GetProperty("Nickname", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null) == "测试豚鼠", "nickname");

            FieldInfo ready = windowType.GetField("ready", BindingFlags.Instance | BindingFlags.NonPublic);
            ready.SetValue(owner, true);
            CheckShareSettings(owner, profile, restore);
            settings = (Window)Activator.CreateInstance(assembly.GetType("WheekKeys.PetSettings", true), BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic, null, new[] { owner }, null);
            CheckSettingsLabels(settings, assembly, owner);
            CheckAccessories(settings, owner, profile, restore);
            var signTab = LogicalElements(settings).OfType<RadioButton>().Single(tab => Equals(tab.Content, "告示牌"));
            signTab.IsChecked = true;
            var publicSign = (Expander)Field(settings, "publicSignEditor");
            publicSign.IsExpanded = true;
            var preview = Field(settings, "previewScene");
            var previewSign = preview.GetType().GetProperty("SignText", BindingFlags.NonPublic | BindingFlags.Instance);
            var signEditor = LogicalElements(settings).OfType<TextBox>().Single(x => System.Windows.Automation.AutomationProperties.GetName(x) == "告示牌文字");
            var saveSign = LogicalElements(settings).OfType<Button>().Single(x => System.Windows.Automation.AutomationProperties.GetAutomationId(x) == "save-sign");
            string savedBefore = File.ReadAllLines(profile)[16];
            signEditor.Text = "  下班一起吃草  ";
            Check((string)previewSign.GetValue(preview, null) == "下班一起吃草" && File.ReadAllLines(profile)[16] == savedBefore, "editing updates only the preview");
            LogicalElements(settings).OfType<RadioButton>().Single(tab => Equals(tab.Content, "键鼠")).IsChecked = true;
            Check((string)previewSign.GetValue(preview, null) == savedBefore, "other sections show the committed sign");
            signTab.IsChecked = true;
            Check(signEditor.Text == "  下班一起吃草  ", "switching sections preserves the draft");
            saveSign.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(signEditor.Text == "下班一起吃草" && File.ReadAllLines(profile)[16] == signEditor.Text, "sign editor saves the normalized line");
            signEditor.Text = string.Concat(Enumerable.Repeat("🥕", 24));
            Check(saveSign.IsEnabled && ((TextBlock)Field(settings, "signCount")).Text == "24 / 24", "count Unicode scalars");
            string lastValid = signEditor.Text;
            signEditor.Text = new string('草', 25);
            Check(!saveSign.IsEnabled && (string)previewSign.GetValue(preview, null) == lastValid, "over-limit input keeps the last valid preview");
            saveSign.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(File.ReadAllLines(profile)[16] == "下班一起吃草", "an invalid edit preserves the saved sign");
            restore.Invoke(owner, null);
            Check(Field(Field(owner, "scene"), "signDrawing") != null && ((Window)owner).Width > 310, "restored sign has room beside the original size pet");
            signEditor.Text = "";
            saveSign.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(File.ReadAllLines(profile)[16] == "" && ((Window)owner).Width == 310, "clearing removes the local sign");
            publicSign.IsExpanded = false;
            CheckTodoSign(owner, settings, profileDirectory);
            CheckStartupRegistration(assembly, owner);
            FieldInfo buttonsField = settings.GetType().GetField("skinButtons", BindingFlags.Instance | BindingFlags.NonPublic);
            IDictionary buttons = (IDictionary)buttonsField.GetValue(settings);
            object restoredSkin = windowType.GetProperty("ActiveSkin", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
            Check((string)skinType.GetField("Id").GetValue(restoredSkin) == "pixel-golden-white", "legacy profile migrated");
            Check(buttons.Keys.Cast<string>().Count(id => id.StartsWith("pixel-", StringComparison.Ordinal)) == 14, "pixel skin button count");
            Check(buttons.Count == 22 && buttons.Keys.Cast<string>().Count(id => id.StartsWith("prone-")) == 8, "eight prone skin buttons");
            foreach (DictionaryEntry entry in buttons)
            {
                Button button = (Button)entry.Value;
                button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                object active = windowType.GetProperty("ActiveSkin", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null);
                string activeId = (string)skinType.GetField("Id").GetValue(active);
                Check(activeId == (string)entry.Key, "clicked skin " + entry.Key);
                string label = (string)skinType.GetField("Name").GetValue(active);
                Check(label.Length > 0 && !label.StartsWith("像素") && System.Windows.Automation.AutomationProperties.GetName(button) == label, "coat label " + activeId);
                string[] lines = File.ReadAllLines(profile);
                Check(lines.Length >= 10 && lines[5] == activeId, "saved skin " + entry.Key);
                Check(lines[15] == "3", "changing coat keeps both accessories");
                Check(lines[0] == "111" && lines[1] == "222" && lines[2] == "310" && lines[3] == "False" && lines[4] == "True" && lines[6] == "False" && lines[7] == "12345" && lines[8] == "6789" && lines[9] == "测试豚鼠", "preserved profile " + entry.Key);
            }
            IDictionary desks = (IDictionary)Field(settings, "deskSkinButtons");
            Check(desks.Count == 4, "four pixel desk skins");
            object network = windowType.GetProperty("Network", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
            network.GetType().GetMethod("ReadPeer", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(network,
                new object[] { "WK1|11111111111111111111111111111111|gold-white|1|2", 1.0 });
            object friendDesktop = Field(owner, "friends");
            MethodInfo updateFriends = friendDesktop.GetType().GetMethod("Update", BindingFlags.Instance | BindingFlags.NonPublic);
            ((Window)owner).Opacity = 0.01;
            ((Window)owner).Show();
            MethodInfo setOpacity = windowType.GetMethod("SetOpacityPercent", BindingFlags.Instance | BindingFlags.NonPublic);
            MethodInfo setClick = windowType.GetMethod("SetClickThrough", BindingFlags.Instance | BindingFlags.NonPublic);
            MethodInfo setAlt = windowType.GetMethod("SetAltHeld", BindingFlags.Instance | BindingFlags.NonPublic);
            IntPtr ownerHandle = new WindowInteropHelper((Window)owner).Handle;
            setClick.Invoke(owner, new object[] { false });
            setAlt.Invoke(owner, new object[] { true });
            setOpacity.Invoke(owner, new object[] { 0.0 });
            Check((GetWindowLong(ownerHandle, -20) & 0x20) != 0, "zero opacity forces main click-through with Alt held");
            setOpacity.Invoke(owner, new object[] { 1.0 });
            Check((GetWindowLong(ownerHandle, -20) & 0x20) == 0, "positive opacity restores main pointer mode");
            MethodInfo setSize = windowType.GetMethod("SetSizePercent", BindingFlags.Instance | BindingFlags.NonPublic);
            setSize.Invoke(owner, new object[] { 0.0 });
            Check((GetWindowLong(ownerHandle, -20) & 0x20) != 0, "zero size forces main click-through with Alt held");
            setSize.Invoke(owner, new object[] { 100.0 });
            Check((GetWindowLong(ownerHandle, -20) & 0x20) == 0, "positive size restores main pointer mode");
            setClick.Invoke(owner, new object[] { true });
            setAlt.Invoke(owner, new object[] { false });
            setSize.Invoke(owner, new object[] { 0.0 });
            setSize.Invoke(owner, new object[] { 100.0 });
            Check((GetWindowLong(ownerHandle, -20) & 0x20) != 0, "positive size restores configured click-through");
            updateFriends.Invoke(friendDesktop, new object[] { network, 1.0, false, true, false });
            object friend = ((IDictionary)Field(friendDesktop, "windows")).Values.Cast<object>().Single();
            object friendScene = Field(friend, "scene");
            PropertyInfo friendAccessories = friendScene.GetType().GetProperty("Accessories");
            Check(Convert.ToInt32(friendAccessories.GetValue(friendScene, null)) == 0, "legacy friend starts without accessories");
            network.GetType().GetMethod("ReadPeer", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(network,
                new object[] { "WE1|11111111111111111111111111111111|2", 1.01 });
            updateFriends.Invoke(friendDesktop, new object[] { network, 1.01, false, true, false });
            Check(Convert.ToInt32(friendAccessories.GetValue(friendScene, null)) == 2, "friend wears their own headphones");
            PropertyInfo friendDesk = friendScene.GetType().GetProperty("Desk");
            object originalFriendDesk = friendDesk.GetValue(friendScene, null);
            foreach (string id in new[] { "meadow", "peach", "mocha", "californian" })
            {
                Check(desks.Contains(id), "desk button " + id);
                ((Button)desks[id]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                object activeDesk = windowType.GetProperty("ActiveDeskSkin", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
                Check((string)activeDesk.GetType().GetField("Id").GetValue(activeDesk) == id, "selected desk " + id);
                Check(File.ReadAllLines(profile)[11] == id, "saved desk " + id);
                Check(ReferenceEquals(friendDesk.GetValue(friendScene, null), originalFriendDesk), "local desk selection preserves the friend's desk");
                updateFriends.Invoke(friendDesktop, new object[] { network, 1.03, false, true, false });
                Check(ReferenceEquals(friendDesk.GetValue(friendScene, null), originalFriendDesk), "network refresh preserves the friend's desk");
            }
            IDictionary cursorButtons = (IDictionary)Field(settings, "cursorThemeButtons");
            Check(cursorButtons.Contains("californian"), "white Californian cursor button");
            string[] themeSettings = File.ReadAllLines(profile);
            Check(themeSettings[14] == "system", "changing desk skin preserves the system cursor selection");
            themeSettings[14] = "californian";
            File.WriteAllLines(profile, themeSettings);
            restore.Invoke(owner, null);
            object cursor = windowType.GetProperty("ActiveCursorTheme", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
            Check((string)Field(cursor, "Id") == "californian", "restore white Californian cursor selection");
            MethodInfo fromId = skinType.GetMethod("FromId", BindingFlags.Static | BindingFlags.Public);
            object oldAlias = fromId.Invoke(null, new object[] { "longhair-buff" });
            Check((string)skinType.GetField("Id").GetValue(oldAlias) == "pixel-longhair-buff", "old alias");
            object fallback = fromId.Invoke(null, new object[] { "unknown-skin-id" });
            Check((string)skinType.GetField("Id").GetValue(fallback) == "pixel-tricolor", "unknown fallback");
            Check((string)skinType.GetField("Id").GetValue(fromId.Invoke(null, new object[] { null })) == "pixel-tricolor", "first launch selects pixel tricolor");
            string[] legacyIds = { "tricolor", "californian", "gold-white", "teddy", "silver-agouti", "longhair" };
            foreach (string legacyId in legacyIds)
            {
                string[] lines = File.ReadAllLines(profile);
                lines[5] = "drawn-" + legacyId;
                lines[6] = "True";
                File.WriteAllLines(profile, lines);
                ready.SetValue(owner, false);
                restore.Invoke(owner, null);
                object restored = windowType.GetProperty("ActiveSkin", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
                object expected = fromId.Invoke(null, new object[] { legacyId });
                Check((string)skinType.GetField("Id").GetValue(restored) == (string)skinType.GetField("Id").GetValue(expected), "old drawn profile " + legacyId);
                Check(Convert.ToInt64(windowType.GetProperty("KeyCount", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null)) == 12345
                    && Convert.ToInt64(windowType.GetProperty("ClickCount", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null)) == 6789
                    && (string)windowType.GetProperty("Nickname", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public).GetValue(owner, null) == "测试豚鼠", "legacy placeholder keeps subsequent fields aligned");
            }
            CheckRetiredSkinProfile(owner, profile, restore);
            CheckRenderLifecycle(assembly);
            CheckNetworkCompatibility(assembly);
            CheckReleaseSelection(assembly);
            Console.WriteLine("PASS: startup registration, settings labels and roundtrips, 22 skin buttons, wheel animation, render lifecycle, legacy aliases, peer names and counters");
            return 0;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine(ex.ToString());
            return 1;
        }
        finally
        {
            if (settings != null) settings.Close();
            FieldInfo ready = windowType.GetField("ready", BindingFlags.Instance | BindingFlags.NonPublic);
            ready.SetValue(owner, false);
            ((Window)owner).Close();
            if (File.Exists(profile)) File.Delete(profile);
            foreach (string name in new[] { "todos.tsv", "todos.tsv.lock" })
                File.Delete(Path.Combine(profileDirectory, name));
            if (Directory.Exists(profileDirectory)) Directory.Delete(profileDirectory);
            Dispatcher.CurrentDispatcher.InvokeShutdown();
        }
    }

    private static void Check(bool condition, string label)
    {
        if (!condition) throw new InvalidOperationException("Check failed: " + label);
    }

    private static void CheckTodoSign(object owner, Window settings, string directory)
    {
        const BindingFlags flags = BindingFlags.Instance | BindingFlags.NonPublic;
        var scene = Field(owner, "scene");
        var network = Field(owner, "peers");
        var store = Field(owner, "Todos");
        var model = store.GetType();
        var input = (TextBox)Field(settings, "todoInput");
        Func<string> sign = () => (string)scene.GetType().GetProperty("SignText", flags).GetValue(scene, null);
        Action<string> publicSign = text => Check((bool)owner.GetType().GetMethod("TrySetSignText", flags)
            .Invoke(owner, new object[] { text, null }), "save room sign");
        Action<string> click = label => LogicalElements(settings).OfType<Button>().Single(b =>
            System.Windows.Automation.AutomationProperties.GetName(b) == label).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Func<string, DateTimeOffset, bool> add = (text, at) => (bool)model.GetMethod("Add", flags).Invoke(store, new object[] { text, at, null });
        Func<object, object> current = value => model.GetProperty("Current", flags).GetValue(value, null);
        Func<object> reload = () => Activator.CreateInstance(model, flags, null, new object[] { directory }, null);
        publicSign("公开营业中");
        input.Text = "  "; click("记下");
        Check(sign() == "公开营业中" && !string.IsNullOrEmpty(((TextBlock)Field(settings, "todoError")).Text), "blank task rejected");
        input.Text = "  寄出样品  "; click("记下");
        string longText = string.Concat(Enumerable.Repeat("🥕", 28)) + "核对明细";
        input.Text = longText; click("记下");
        Check(input.Text == "" && sign() == "☐ 寄出样品" && (string)Field(current(reload()), "Text") == "寄出样品", "first task persists on the carrot sign");
        Check((string)network.GetType().GetField("SignText").GetValue(network) == sign()
            && File.ReadAllLines(Path.Combine(directory, "settings.txt"))[16] == "公开营业中", "only the current sign is shared and the old notice is preserved");
        var recipient = Activator.CreateInstance(network.GetType(), true);
        const string brokerKey = "WHEEKKEYS_ROOM_BROKER";
        string previousBroker = Environment.GetEnvironmentVariable(brokerKey);
        try
        {
            Environment.SetEnvironmentVariable(brokerKey, "invalid");
            network.GetType().GetMethod("EnterRoom").Invoke(network, new object[] { "ABCDEFGHIJKLMNOP47UL", true, true, null });
        }
        finally { Environment.SetEnvironmentVariable(brokerKey, previousBroker); }
        var transport = Field(network, "room");
        transport.GetType().GetField("connected", flags).SetValue(transport, true);
        CheckTodoBroadcast(owner, recipient, 1.0, "☐ 寄出样品");
        publicSign("晚点再聊");
        Check(sign() == "☐ 寄出样品", "editing the fallback notice keeps the current todo on the sign");
        Check((bool)scene.GetType().GetMethod("ContainsSign", flags).Invoke(scene, new object[] { new Point(455, 245) })
            && !(bool)scene.GetType().GetMethod("ContainsSign", flags).Invoke(scene, new object[] { new Point(150, 170) }), "only the drawn sign accepts a task click");
        click("完成");
        string shortened = "☐ " + string.Concat(Enumerable.Repeat("🥕", 21)) + "…";
        Check(sign() == shortened && (string)Field(current(store), "Text") == longText, "finishing advances to the next task with its full text preserved");
        CheckTodoBroadcast(owner, recipient, 1.1, shortened);
        new WindowInteropHelper(settings).EnsureHandle();
        click("待办表");
        var history = (Window)Field(settings, "historyWindow");
        var list = (ListBox)Field(settings, "historyList");
        var period = (ComboBox)Field(settings, "historyPeriod");
        var date = (DatePicker)Field(settings, "historyDate");
        Func<string[]> labels = () => list.Items.Cast<object>().Select(row =>
            (string)row.GetType().GetProperty("Label").GetValue(row, null)).ToArray();
        try
        {
            string[] today = labels();
            Check(today.Any(line => line.Contains("☑") && line.Contains("寄出样品")) && today.Any(line => line.Contains(longText)), "today shows complete sentences and statuses");
            list.SelectedIndex = Array.FindIndex(today, line => line.Contains(longText));
            ((Button)Field(settings, "finishSelected")).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(sign() == "晚点再聊" && current(reload()) == null, "history completion restores the saved room notice");
            CheckTodoBroadcast(owner, recipient, 1.2, "晚点再聊");
            publicSign("");
            Check(sign() == "", "empty queue with no public sign hides the board");
            CheckTodoBroadcast(owner, recipient, 1.3, "");
            var dec31 = new DateTimeOffset(2001, 12, 31, 22, 4, 0, TimeSpan.FromHours(8));
            Check(add("跨年完成", dec31), "save a year-end task");
            var id = Field(current(store), "Id");
            Check((bool)model.GetMethod("Complete", flags).Invoke(store, new object[] { id, dec31.AddHours(4), null }), "complete next year");
            Check(add("同月", dec31.AddDays(-11)) && add("同年", dec31.AddMonths(-1)) && add("次年", dec31.AddDays(1)), "save entries in adjacent periods");
            date.SelectedDate = dec31.Date;
            string[] day = labels();
            Check(day.Length == 2 && day[1].Contains("跨年完成") && day[1].Contains("完成于 2002-01-01 02:04"), "day groups by capture date and shows cross-year completion time");
            period.SelectedIndex = 1;
            Check(labels().Length == 4 && labels().Any(line => line.Contains("同月")), "month groups two dates in December");
            period.SelectedIndex = 2;
            string[] year = labels();
            Check(year.Length == 5 && year.Any(line => line.Contains("同年")) && !year.Any(line => line.Contains("次年")), "year groups November and December only");
            DateTime previous = date.SelectedDate.Value;
            LogicalElements(history).OfType<Button>().Single(b => System.Windows.Automation.AutomationProperties.GetName(b) == "下一期")
                .RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(date.SelectedDate == previous.AddYears(1) && labels().Length == 2 && labels()[1].Contains("次年"), "year navigation shows the next year's entries");
            using (new FileStream(Path.Combine(directory, "todos.tsv.lock"), FileMode.Open, FileAccess.ReadWrite, FileShare.None))
                Check(!add("锁冲突", dec31), "busy store rejects a write");
            Check((string)Field(current(reload()), "Text") == "同月", "failed writes preserve the queue");
            while (current(store) != null)
                Check((bool)owner.GetType().GetMethod("CompleteTodo", flags).Invoke(owner, new object[] { Field(current(store), "Id"), null }), "drain remaining test tasks");
        }
        finally { history.Close(); ((IDisposable)network).Dispose(); ((IDisposable)recipient).Dispose(); }
        Console.WriteLine("PASS: room receives only the current todo sign, queue persistence, long text, write failure, daily/monthly/yearly local history");
    }

    private static void CheckTodoBroadcast(object owner, object recipient, double now, string expected)
    {
        const BindingFlags flags = BindingFlags.Instance | BindingFlags.NonPublic;
        var host = Field(owner, "peers");
        object skin = owner.GetType().GetProperty("ActiveSkin", flags).GetValue(owner, null);
        object accessories = owner.GetType().GetProperty("Accessories", flags).GetValue(owner, null);
        host.GetType().GetMethod("Tick").Invoke(host, new object[] { now, skin, 0L, 0L, "", accessories });
        var room = Field(host, "room");
        var pending = (System.Collections.Generic.Queue<string>)Field(room, "outgoing");
        var ready = (System.Threading.SemaphoreSlim)Field(room, "outgoingReady");
        int signs = 0;
        while (ready.Wait(0))
        {
            string packet = pending.Dequeue();
            if (packet.StartsWith("WB1|", StringComparison.Ordinal))
            {
                string[] fields = packet.Split('|');
                Check(fields.Length == 3 && System.Text.Encoding.UTF8.GetString(Convert.FromBase64String(fields[2])) == expected,
                    "room payload contains exactly the current caption");
                signs++;
            }
            recipient.GetType().GetMethod("ReadPeer", flags).Invoke(recipient, new object[] { packet, now });
        }
        var members = (IDictionary)recipient.GetType().GetProperty("Members").GetValue(recipient, null);
        object peer = members[(string)Field(host, "session")];
        Check(signs == 1 && peer != null && (string)peer.GetType().GetField("SignText").GetValue(peer) == expected,
            "friend receives the updated caption on the next room tick");
    }

    private static void CheckAccessories(Window settings, object owner, string profile, MethodInfo restore)
    {
        var switches = LogicalElements(settings).OfType<ToggleButton>();
        ToggleButton glasses = switches.Single(b => System.Windows.Automation.AutomationProperties.GetAutomationId(b) == "accessory-sunglasses");
        ToggleButton headphones = switches.Single(b => System.Windows.Automation.AutomationProperties.GetAutomationId(b) == "accessory-headphones");
        object scene = Field(owner, "scene");
        PropertyInfo selection = scene.GetType().GetProperty("Accessories");
        Check(glasses.IsChecked == false && headphones.IsChecked == false && Convert.ToInt32(selection.GetValue(scene, null)) == 0,
            "legacy profile starts with neither accessory");
        string blocked = profile + ".tmp";
        Directory.CreateDirectory(blocked);
        glasses.IsChecked = true;
        Check(glasses.IsChecked == false && Convert.ToInt32(selection.GetValue(scene, null)) == 0 &&
            LogicalElements(settings).OfType<TextBlock>().Any(t => t.Text.Contains("饰品保存失败") && t.Visibility == Visibility.Visible),
            "failed accessory save restores switch and model and shows notice");
        Directory.Delete(blocked);
        glasses.IsChecked = true;
        Check(File.ReadAllLines(profile)[15] == "1", "wear sunglasses after retry");
        headphones.IsChecked = true;
        string[] both = File.ReadAllLines(profile);
        Check(both[15] == "3", "wear both accessories");
        glasses.IsChecked = false;
        Check(File.ReadAllLines(profile)[15] == "2", "remove glasses independently");
        headphones.IsChecked = false;
        Check(File.ReadAllLines(profile)[15] == "0", "remove both");
        File.WriteAllLines(profile, both);
        restore.Invoke(owner, null);
        Check(Convert.ToInt32(selection.GetValue(scene, null)) == 3, "restore both on next launch");
        both[15] = "unknown";
        File.WriteAllLines(profile, both);
        restore.Invoke(owner, null);
        Check(Convert.ToInt32(selection.GetValue(scene, null)) == 0, "invalid setting falls back to no accessories");
        headphones.IsChecked = true;
        glasses.IsChecked = true;
    }

    private static void CheckReleaseSelection(Assembly app)
    {
        Type updater = app.GetType("WheekKeys.AppUpdater", true);
        const BindingFlags methods = BindingFlags.Static | BindingFlags.NonPublic;
        const string page = "https://github.com/gwtt/guinea-pig-keyboard/releases/tag/v0.1.6";
        MethodInfo newer = updater.GetMethod("IsNewer", methods);
        object fallback = updater.GetMethod("ParseReleasePage", methods).Invoke(null, new object[] { new Uri(page) });
        Check((bool)Field(fallback, "OpenReleasePage") && ((Uri)Field(fallback, "Download")).AbsoluteUri == page,
            "fallback opens the official release page");
        string version = (string)Field(fallback, "Version");
        Check((bool)newer.Invoke(null, new object[] { version, "0.1.5" }) &&
            !(bool)newer.Invoke(null, new object[] { version, "0.1.6" }), "release page does not update to the same version");
        object manifest = updater.GetMethod("ParseRelease", methods).Invoke(null, new object[] {
            "{\"tag_name\":\"v0.1.6\",\"assets\":[{\"name\":\"test.exe\",\"browser_download_url\":\"https://example.test/test.exe\"}," +
            "{\"name\":\"WheekKeys.exe\",\"browser_download_url\":\"https://example.test/WheekKeys.exe\",\"digest\":\"sha256:" + new string('a', 64) + "\"}]}" });
        Check(!((bool)Field(manifest, "OpenReleasePage")) && ((Uri)Field(manifest, "Download")).AbsolutePath == "/WheekKeys.exe" &&
            (string)Field(manifest, "Sha256") == new string('a', 64), "updater selects the Windows asset and its checksum");
    }

    private static void CheckShareSettings(object owner, string profile, MethodInfo restore)
    {
        const BindingFlags flags = BindingFlags.Instance | BindingFlags.NonPublic;
        Type type = owner.GetType();
        object peer = type.GetProperty("Network", flags).GetValue(owner, null);
        PropertyInfo preference = peer.GetType().GetProperty("PrivateShareActivity");
        MethodInfo set = type.GetMethod("SetShareActivity", flags);
        Check((bool)preference.GetValue(peer, null), "old profile defaults to private sharing");
        Check((bool)set.Invoke(owner, new object[] { false }) && File.ReadAllLines(profile)[17] == "False", "private choice saved");
        preference.SetValue(peer, true, null);
        restore.Invoke(owner, null);
        Check(!(bool)preference.GetValue(peer, null), "private choice restored");
        string[] damaged = File.ReadAllLines(profile);
        damaged[17] = "unknown";
        File.WriteAllLines(profile, damaged);
        preference.SetValue(peer, true, null);
        restore.Invoke(owner, null);
        Check(!(bool)preference.GetValue(peer, null), "unreadable preference keeps sharing off");
        string blocked = profile + ".tmp";
        Directory.CreateDirectory(blocked);
        Check(!(bool)set.Invoke(owner, new object[] { true }) && !(bool)preference.GetValue(peer, null), "failed enable stays off");
        Directory.Delete(blocked);
        Check((bool)set.Invoke(owner, new object[] { true }), "enable retry saves");
        Directory.CreateDirectory(blocked);
        Check(!(bool)set.Invoke(owner, new object[] { false }) && !(bool)preference.GetValue(peer, null), "failed disable remains off");
        Check((bool)Field(owner, "settingsDirty"), "failed disable schedules retry");
        Check(!(bool)peer.GetType().GetProperty("ShareActivity").GetValue(peer, null), "failed disable does not resume sharing");
        Directory.Delete(blocked);
        Check((bool)type.GetMethod("SaveSettings", flags).Invoke(owner, null) && File.ReadAllLines(profile)[17] == "False", "scheduled retry saves disabled choice");
        Check((bool)set.Invoke(owner, new object[] { true }), "restore default for remaining checks");
        FieldInfo membership = peer.GetType().GetField("membership", flags);
        Type memberType = peer.GetType().Assembly.GetType("WheekKeys.RoomMembership", true);
        membership.SetValue(peer, Activator.CreateInstance(memberType, new object[] { "1234567890abcdef1234567890abcdef", true, true, null }));
        Check(!(bool)peer.GetType().GetProperty("ShareActivity").GetValue(peer, null), "public room starts off");
        Check((bool)set.Invoke(owner, new object[] { true }) && (bool)preference.GetValue(peer, null) && File.ReadAllLines(profile)[17] == "True", "public choice preserves private choice");
        membership.SetValue(peer, Activator.CreateInstance(memberType, new object[] { "1234567890abcdef1234567890abcdef", false, false, null }));
        Check(!(bool)peer.GetType().GetProperty("ShareActivity").GetValue(peer, null) && !(bool)set.Invoke(owner, new object[] { true }), "unknown visibility blocks sharing");
        membership.SetValue(peer, null);
    }

    private static void CheckSettingsLabels(Window settings, Assembly app, object owner)
    {
        TextBlock[] texts = LogicalElements(settings).OfType<TextBlock>().ToArray();
        TextBlock title = texts.Single(element => element.Text == "豚鼠键盘");
        string version = app.GetCustomAttribute<AssemblyInformationalVersionAttribute>().InformationalVersion;
        TextBlock versionLabel = texts.Single(element => element.Text == "v" + version);
        Check(!texts.Any(element => element.Text.Contains("桌宠设置")), "header omits the settings subtitle");
        Check(versionLabel.FontSize < title.FontSize && !Equals(versionLabel.Foreground, title.Foreground),
            "settings version label appears in smaller muted text");
        Button update = LogicalElements(settings).OfType<Button>().Single(button => System.Windows.Automation.AutomationProperties.GetAutomationId(button) == "install-update");
        Check(update.Visibility == Visibility.Collapsed, "update button hidden initially");
        var aboutPage = (DependencyObject)Field(settings, "aboutScroll");
        Check(LogicalElements(aboutPage).Contains(update) && LogicalElements(aboutPage).Contains(versionLabel), "About contains version and update");
        var tabs = LogicalElements(settings).OfType<RadioButton>().ToArray();
        Check(tabs.Single(tab => Equals(tab.Content, "装扮")).IsChecked == true &&
            tabs.Single(tab => Equals(tab.Content, "毛色")).IsChecked == true, "opens on outfit and coats");
        Check(Field(settings, "desktopControls") == null && ((Image)Field(settings, "groupCode")).Source == null,
            "first open defers desktop controls and the QQ image");
        var skins = (Array)app.GetType("WheekKeys.PetSkin").GetField("All").GetValue(null);
        var portrait = settings.GetType().GetMethod("Portrait", BindingFlags.NonPublic | BindingFlags.Static);
        for (int index = 0; index < skins.Length; index++)
        {
            var cell = portrait.Invoke(null, new[] { skins.GetValue(index) }) as CroppedBitmap;
            Check(cell != null && cell.SourceRect == new Int32Rect(index % 8 * 72, index / 8 * 64, 72, 64),
                "built-in panel coat uses its packaged atlas cell " + index);
        }
        tabs.Single(tab => Equals(tab.Content, "桌面")).IsChecked = true;
        Check(ButtonText(update) == "更新到最新版本", "fixed update button text");
        Check(!LogicalElements(settings).OfType<Button>().Any(button => ButtonText(button) == "检查更新"), "no manual update check button");
        Check(LogicalElements(settings).OfType<Button>().Any(button => ButtonText(button) == "反馈问题"), "settings feedback entry");
        Check(!LogicalElements(settings).OfType<Button>().Any(button => ButtonText(button) == "回到右下角"), "no move-to-corner setting");
        var sliders = LogicalElements(settings).OfType<Slider>().ToArray();
        Slider size = sliders.Single(slider => System.Windows.Automation.AutomationProperties.GetAutomationId(slider) == "pet-size");
        Slider opacity = sliders.Single(slider => System.Windows.Automation.AutomationProperties.GetAutomationId(slider) == "pet-opacity");
        Check(size.Minimum == 0 && size.Maximum == 100 && opacity.Minimum == 0 && opacity.Maximum == 100, "both display sliders span zero to 100 percent");
        size.Value = 42;
        Check(((Window)owner).Width == 130.2, "size slider applies a percentage of the base width");
        opacity.Value = 64;
        Check(((Window)owner).Opacity == 0.64, "opacity preview");
        MethodInfo save = owner.GetType().GetMethod("SaveSettings", BindingFlags.Instance | BindingFlags.NonPublic);
        save.Invoke(owner, null);
        var profile = File.ReadAllLines((string)Field(owner, "settingsPath"));
        Check(profile[13] == "64", "appearance preferences are persisted");
        size.Value = 0;
        opacity.Value = 0;
        var view = (UIElement)((Window)owner).Content;
        Check(view.Visibility == Visibility.Collapsed, "zero size hides the pet and its overlays");
        save.Invoke(owner, null);
        owner.GetType().GetMethod("SetSizePercent", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(owner, new object[] { 60.0 });
        ((Window)owner).Opacity = 1;
        owner.GetType().GetMethod("RestoreSettings", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(owner, null);
        Check(view.Visibility == Visibility.Collapsed && ((Window)owner).Opacity == 0, "zero size and opacity survive saving and loading");
        var restoreButton = (Button)Field(settings, "restore");
        restoreButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Check(size.Value == 60 && opacity.Value == 100, "recover both zero values");
        opacity.Value = 45;
        size.Value = 0;
        restoreButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Check(size.Value == 60 && opacity.Value == 45, "restoring a hidden pet preserves nonzero opacity");
        size.Value = 100;
        opacity.Value = 100;
        Check(((Window)owner).Width == 310 && ((Window)owner).Opacity == 1 && view.Visibility == Visibility.Visible, "both appearance sliders recover from zero");
        var grid = (UniformGrid)Field(settings, "skinGrid");
        var groupButtons = (IDictionary)Field(settings, "groupButtons");
        foreach (string group in new[] { "短毛", "长毛", "趴趴猪" })
        {
            ((Button)groupButtons[group]).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            var visible = grid.Children.OfType<FrameworkElement>().Where(tile => tile.Visibility == Visibility.Visible).ToArray();
            Check(visible.Length == (group == "趴趴猪" ? 8 : 7) && visible.All(tile => Equals(tile.Tag, group)), "filter " + group);
        }
        var support = LogicalElements(settings).OfType<Button>().Single(b => ButtonText(b) == "爱发电支持");
        var qq = LogicalElements(settings).OfType<Button>().Single(b => ButtonText(b) == "QQ 群");
        var exit = LogicalElements(settings).OfType<Button>().Single(b => ButtonText(b) == "退出桌宠");
        var footer = LogicalTreeHelper.GetParent(support);
        Check(footer == LogicalTreeHelper.GetParent(qq) && footer == LogicalTreeHelper.GetParent(exit) &&
            !LogicalElements(aboutPage).Contains(footer), "three core actions share the persistent footer");
        var overlay = (Grid)Field(settings, "groupOverlay");
        qq.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Check(overlay.Visibility == Visibility.Visible && LogicalElements(overlay).OfType<Image>().Single().Source != null,
            "QQ opens the packaged group code in one click");
        qq.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Check(overlay.Visibility == Visibility.Collapsed, "QQ toggles without leaving the current page");
        object updater = owner.GetType().GetProperty("Updater", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(owner, null);
        Type updaterType = updater.GetType();
        Type releaseType = updaterType.GetNestedType("Release", BindingFlags.NonPublic);
        object release = Activator.CreateInstance(releaseType, true);
        releaseType.GetField("Version", BindingFlags.Instance | BindingFlags.NonPublic).SetValue(release, "99.12.34");
        PropertyInfo available = updaterType.GetProperty("Available", BindingFlags.Instance | BindingFlags.NonPublic);
        Action changed = (Action)updaterType.GetField("Changed", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(updater);
        available.SetValue(updater, release, null);
        changed();
        Check(update.Visibility == Visibility.Visible && ButtonText(update) == "更新到最新版本" && Convert.ToString(update.ToolTip).Contains("99.12.34"), "available release shows button and target version");
        available.SetValue(updater, null, null);
        changed();
        Check(update.Visibility == Visibility.Collapsed, "update button hidden after release removed");
        Check(!LogicalText(settings).Any(text => text.Contains("搜狗")), "no Sogou hiding setting");
        var network = (DockPanel)Field(settings, "networkPage");
        var labels = LogicalElements(network).OfType<Button>().Select(button =>
            System.Windows.Automation.AutomationProperties.GetName(button)).ToArray();
        Check(labels.Contains("创建私密房间") && labels.Contains("创建公开房间") && labels.Contains("凭码加入"), "direct room actions");
        Check(!LogicalElements(network).OfType<Button>().Any(button => ButtonText(button).Contains("局域网")), "no LAN discovery entry");
        Check(LogicalText(network).Contains("公开房间"), "public room list in lobby");
        CheckLobbyActions(settings, app, owner);
    }

    private static void CheckLobbyActions(Window settings, Assembly app, object owner)
    {
        const BindingFlags flags = BindingFlags.Instance | BindingFlags.NonPublic;
        const string brokerKey = "WHEEKKEYS_ROOM_BROKER";
        string originalBroker = Environment.GetEnvironmentVariable(brokerKey);
        var tabs = LogicalElements(settings).OfType<RadioButton>().ToArray();
        var network = owner.GetType().GetProperty("Network", flags).GetValue(owner, null);
        var keyCountField = owner.GetType().GetField("keyCount", flags);
        long savedKeyCount = (long)keyCountField.GetValue(owner);
        var roomPublic = network.GetType().GetProperty("RoomPublic");
        var roomCode = network.GetType().GetProperty("RoomCode");
        var buttons = LogicalElements((DockPanel)Field(settings, "networkPage")).OfType<Button>().ToArray();
        Action<string> click = name => buttons.Single(button =>
            System.Windows.Automation.AutomationProperties.GetName(button) == name).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        try
        {
            Environment.SetEnvironmentVariable(brokerKey, "invalid");
            tabs.Single(tab => Equals(tab.Content, "房间")).IsChecked = true;
            Check(Field(settings, "roomDirectory") != null, "opening lobby starts discovery");
            Check(!buttons.Any(button => ButtonText(button).Contains("房间键盘")), "联机页没有独立的键盘按钮");
            foreach (bool isPublic in new[] { false, true })
            {
                click(isPublic ? "创建公开房间" : "创建私密房间");
                Check(roomCode.GetValue(network, null) != null && (bool)roomPublic.GetValue(network, null) == isPublic,
                    "room created with the chosen visibility");
                Check(Field(settings, "roomDirectory") == null, "in-room view closes browsing connection");
                var transport = Field(network, "room");
                transport.GetType().GetField("connected", flags).SetValue(transport, true);
                settings.GetType().GetMethod("RefreshActivity", flags).Invoke(settings, null);
                var onKey = owner.GetType().GetMethod("OnKey", flags);
                var pending = Field(network, "pendingActions");
                onKey.Invoke(owner, new object[] { 0x10, true });
                var actions = ((IEnumerable)pending).Cast<object>().ToArray();
                if (isPublic) Check(actions.Length == 0, "公开房间默认关闭同步时不发送游戏按键");
                else
                {
                    Check(actions.Length == 1 && (int)actions[0].GetType().GetField("Scan").GetValue(actions[0]) == 0x10,
                        "切到游戏按 Q 时直接同步真实键位 Q");
                    pending.GetType().GetMethod("Clear").Invoke(pending, null);
                    settings.Opacity = 0;
                    settings.Show();
                    settings.Activate();
                    settings.UpdateLayout();
                    onKey.Invoke(owner, new object[] { 0x10, true });
                    actions = ((IEnumerable)pending).Cast<object>().ToArray();
                    Check(actions.Length == 1 && (int)actions[0].GetType().GetField("Scan").GetValue(actions[0]) == 0x10,
                        "联机页打开时按 Q 也只同步一次真实键位");
                    pending.GetType().GetMethod("Clear").Invoke(pending, null);
                    var panelField = owner.GetType().GetField("settingsWindow", flags);
                    object originalPanel = panelField.GetValue(owner);
                    panelField.SetValue(owner, settings);
                    try
                    {
                        tabs.Single(tab => Equals(tab.Content, "装扮")).IsChecked = true;
                        tabs.Single(tab => Equals(tab.Content, "告示牌")).IsChecked = true;
                        var draft = (TextBox)Field(settings, "todoInput");
                        settings.UpdateLayout();
                        draft.BringIntoView();
                        Pump();
                        draft.Focus();
                        Check((bool)settings.GetType().GetProperty("IsEditingTodo", flags).GetValue(settings, null),
                            "待办输入框获得焦点 (visible=" + draft.IsVisible + ", active=" + settings.IsActive + ", page=" + Field(settings, "currentPage") + ", section=" + Field(settings, "currentSection") + ")");
                        onKey.Invoke(owner, new object[] { 0x10, true });
                        Check(((ICollection)pending).Count == 0, "动作分享开启时，记录下一条待办的按键仍然只留在本机");
                        tabs.Single(tab => Equals(tab.Content, "房间")).IsChecked = true;
                    }
                    finally { panelField.SetValue(owner, originalPanel); }
                    settings.Hide();
                }
                click("退出房间");
            }
            const string code = "ABCDEFGHIJKLMNOP47UL";
            Type directory = app.GetType("WheekKeys.RoomDirectory", true);
            MethodInfo parse = directory.GetMethod("Parse", BindingFlags.Static | BindingFlags.NonPublic);
            Array entries = Array.CreateInstance(parse.ReturnType, 1);
            foreach (int count in new[] { 16, 2 })
            {
                string encodedName = count == 16 ? "" : "6Iqx55Sf";
                entries.SetValue(parse.Invoke(null, new object[] { "WD2|" + code + "|" + new string('a', 32) + "|" + count + "|" + encodedName, 1.0 }), 0);
                settings.GetType().GetMethod("ShowPublicRooms", flags).Invoke(settings, new object[] { entries });
                var list = (StackPanel)Field(settings, "publicRooms");
                Check(LogicalText(list).Contains(count == 16 ? "小豚鼠的公开房间" : "花生的公开房间"), "public room title uses the owner's name");
                var join = LogicalElements(list).OfType<Button>().Single();
                Check(join.IsEnabled == (count < 16), "full room disables row action");
                if (join.IsEnabled) join.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            }
            Check(Equals(roomCode.GetValue(network, null), code) && (bool)roomPublic.GetValue(network, null), "row joins listed room");
            click("退出房间");
            tabs.Single(tab => Equals(tab.Content, "装扮")).IsChecked = true;
            Check(Field(settings, "roomDirectory") == null, "leaving lobby stops discovery");
        }
        finally
        {
            keyCountField.SetValue(owner, savedKeyCount);
            Environment.SetEnvironmentVariable(brokerKey, originalBroker);
            ((IDisposable)network).Dispose();
        }
    }

    private static void CheckStartupRegistration(Assembly app, object owner)
    {
        const string runPath = @"Software\Microsoft\Windows\CurrentVersion\Run";
        const string approvalPath = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run";
        string sandboxPath = @"Software\WheekKeys-StartupTest-" + Guid.NewGuid().ToString("N");
        BindingFlags flags = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
        Type settingsType = app.GetType("WheekKeys.PetSettings", true);
        Type registrationType = app.GetType("WheekKeys.StartupRegistration", true);
        Window panel = null;
        Func<RegistryKey, ToggleButton> open = delegate(RegistryKey key) {
            if (panel != null) panel.Close();
            object registration = Activator.CreateInstance(registrationType, flags, null, new object[] { key }, null);
            panel = (Window)Activator.CreateInstance(settingsType, flags, null, new[] { owner, registration }, null);
            LogicalElements(panel).OfType<RadioButton>().Single(tab => Equals(tab.Content, "桌面")).IsChecked = true;
            return (ToggleButton)Field(panel, "startupSwitch");
        };
        Action<ToggleButton> click = button => typeof(ToggleButton).GetMethod("OnClick", flags).Invoke(button, null);
        using (RegistryKey sandbox = Registry.CurrentUser.CreateSubKey(sandboxPath))
        try
        {
            ToggleButton toggle = open(sandbox);
            Check(toggle.IsChecked == false && sandbox.OpenSubKey(runPath) == null, "opening settings creates no startup item");
            click(toggle);
            using (RegistryKey run = sandbox.OpenSubKey(runPath, true))
            using (RegistryKey approval = sandbox.CreateSubKey(approvalPath))
            {
                string command = "\"" + app.Location + "\"";
                Check(toggle.IsChecked == true && (string)run.GetValue("WheekKeys") == command, "enable registers quoted executable");
                run.SetValue("OtherApp", "keep");
                toggle = open(sandbox);
                Check(toggle.IsChecked == true, "reopened startup switch reads system state");
                click(toggle);
                Check(open(sandbox).IsChecked == false && run.GetValue("WheekKeys") == null && (string)run.GetValue("OtherApp") == "keep", "disable removes only this startup item");
                using (RegistryKey readOnly = Registry.CurrentUser.OpenSubKey(sandboxPath))
                {
                    toggle = open(readOnly);
                    click(toggle);
                    Check(toggle.IsChecked == false && run.GetValue("WheekKeys") == null && ((TextBlock)Field(panel, "startupStatus")).Text.Length > 0, "failed startup write restores switch and shows error");
                }
                run.SetValue("WheekKeys", @"C:\old\WheekKeys.exe");
                toggle = open(sandbox);
                Check(toggle.IsChecked == false, "moved app detects stale startup command");
                click(toggle);
                Check((string)run.GetValue("WheekKeys") == command, "enable repairs stale executable path");
                approval.SetValue("WheekKeys", new byte[] { 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 });
                toggle = open(sandbox);
                Check(toggle.IsChecked == false && !toggle.IsEnabled && (string)run.GetValue("WheekKeys") == command, "system-disabled startup remains disabled");
                approval.DeleteValue("WheekKeys");
                Check(open(sandbox).IsChecked == true, "system re-enable is reflected");
            }
        }
        finally
        {
            if (panel != null) panel.Close();
            Registry.CurrentUser.DeleteSubKeyTree(sandboxPath);
        }
    }

    private static string ButtonText(Button button)
    {
        TextBlock content = button.Content as TextBlock;
        return content == null ? Convert.ToString(button.Content) : content.Text;
    }

    private static System.Collections.Generic.IEnumerable<DependencyObject> LogicalElements(DependencyObject root)
    {
        yield return root;
        foreach (object child in LogicalTreeHelper.GetChildren(root))
        {
            DependencyObject element = child as DependencyObject;
            if (element != null)
                foreach (DependencyObject value in LogicalElements(element)) yield return value;
        }
    }

    private static System.Collections.Generic.IEnumerable<string> LogicalText(DependencyObject root)
    {
        TextBlock text = root as TextBlock;
        if (text != null) yield return text.Text ?? "";
        string name = System.Windows.Automation.AutomationProperties.GetName(root);
        if (!String.IsNullOrEmpty(name)) yield return name;
        foreach (object child in LogicalTreeHelper.GetChildren(root))
        {
            DependencyObject element = child as DependencyObject;
            if (element != null)
                foreach (string value in LogicalText(element)) yield return value;
        }
    }

    private static object Field(object value, string name)
    {
        return value.GetType().GetField(name, BindingFlags.Instance | BindingFlags.NonPublic).GetValue(value);
    }

    private static void Pump()
    {
        var frame = new DispatcherFrame();
        Dispatcher.CurrentDispatcher.BeginInvoke(DispatcherPriority.Background, new Action(delegate { frame.Continue = false; }));
        Dispatcher.PushFrame(frame);
    }

    private static void CheckRetiredSkinProfile(object owner, string profile, MethodInfo restore)
    {
        string[] lines = File.ReadAllLines(profile);
        lines[5] = "wheek-old-coat";
        File.WriteAllLines(profile, lines);
        restore.Invoke(owner, null);
        const BindingFlags instance = BindingFlags.Instance | BindingFlags.NonPublic;
        object skin = owner.GetType().GetProperty("ActiveSkin", instance).GetValue(owner, null);
        Check((string)skin.GetType().GetField("Id").GetValue(skin) == "pixel-tricolor" && !((Window)owner).AllowDrop, "retired local pack falls back to built-in tricolor");
        Check((string)owner.GetType().GetProperty("Nickname", instance).GetValue(owner, null) == lines[9], "legacy nickname survives fallback");
    }

    private static void CheckRenderLifecycle(Assembly assembly)
    {
        Type sceneType = assembly.GetType("WheekKeys.PixelPetScene", true);
        Type skinType = assembly.GetType("WheekKeys.PetSkin", true);
        var scene = (FrameworkElement)Activator.CreateInstance(sceneType);
        var options = new HwndSourceParameters("Pixel skin lifecycle test")
            { WindowStyle = unchecked((int)0x80000000), Width = 400, Height = 308 };
        using (var host = new HwndSource(options))
        {
            host.RootVisual = scene;
            scene.Measure(new Size(400, 308));
            scene.Arrange(new Rect(0, 0, 400, 308));
            scene.UpdateLayout();
            Pump();
            object pixel = skinType.GetMethod("FromId").Invoke(null, new object[] { "pixel-longhair-tricolor" });
            sceneType.GetProperty("Skin").SetValue(scene, pixel, null);
            Pump();
            Check(scene.IsLoaded && ((DispatcherTimer)Field(scene, "gaze")).IsEnabled, "pixel gaze started");
            CheckDozing(scene);
            CheckWheelInput(assembly, host, scene);
            sceneType.GetMethod("PressKey").Invoke(scene, new object[] { 47 });
            object left = Field(scene, "left"), right = Field(scene, "right");
            Check((bool)left.GetType().GetField("Active").GetValue(left)
                || (bool)right.GetType().GetField("Active").GetValue(right), "pixel key forwarding");
            sceneType.GetMethod("MoveMouse").Invoke(scene, new object[] { 90.0, -30.0 });
            Check((Point)Field(scene, "mouseDestination") != new Point(31, 243), "pixel mouse forwarding");
            sceneType.GetMethod("ClickMouse").Invoke(scene, new object[] { true });
            Check((bool)Field(scene, "rightButton"), "pixel click forwarding");
            sceneType.GetProperty("ShowKeyLabels").SetValue(scene, false, null);
            Check(!(bool)scene.GetType().GetProperty("ShowKeyLabels").GetValue(scene, null), "label forwarding");
            host.RootVisual = null;
            Pump();
            Check(!((DispatcherTimer)Field(scene, "gaze")).IsEnabled
                && !((DispatcherTimer)Field(scene, "animation")).IsEnabled, "detached timers stopped");
        }
    }

    private static void CheckDozing(FrameworkElement scene)
    {
        Type type = scene.GetType();
        var advance = type.GetMethod("AdvanceFace", BindingFlags.NonPublic | BindingFlags.Instance);
        object sleep = Field(scene, "sleep");
        var lastInput = sleep.GetType().GetField("lastActivity", BindingFlags.NonPublic | BindingFlags.Instance);
        var progress = sleep.GetType().GetMethod("Progress");
        var clock = (System.Diagnostics.Stopwatch)Field(scene, "clock");
        double start = (double)lastInput.GetValue(sleep);
        Check((double)progress.Invoke(sleep, new object[] { start + 29999 }) == 0, "awake before idle delay");
        Check((double)progress.Invoke(sleep, new object[] { start + 30700 }) == 1, "settles into sleepy eyes");
        Action asleep = delegate {
            double now = clock.Elapsed.TotalMilliseconds;
            lastInput.SetValue(sleep, now - 32000);
            advance.Invoke(scene, new object[] { now });
            Check((double)progress.Invoke(sleep, new object[] { now }) == 1, "sleeping without input");
        };
        asleep();
        type.GetMethod("MoveMouse").Invoke(scene, new object[] { 0.0, 0.0 });
        type.GetMethod("ScrollMouse").Invoke(scene, new object[] { 0 });
        Check((double)progress.Invoke(sleep, new object[] { clock.Elapsed.TotalMilliseconds }) == 1, "zero mouse deltas preserve sleep");
        foreach (Action input in new Action[] {
            delegate { type.GetMethod("PressKey").Invoke(scene, new object[] { 47 }); },
            delegate { type.GetMethod("MoveMouse").Invoke(scene, new object[] { 2.0, 2.0 }); },
            delegate { type.GetMethod("ClickMouse").Invoke(scene, new object[] { false }); },
            delegate { type.GetMethod("ScrollMouse").Invoke(scene, new object[] { 120 }); }
        }) {
            asleep();
            input();
            Check((double)progress.Invoke(sleep, new object[] { clock.Elapsed.TotalMilliseconds }) == 0
                && (double)lastInput.GetValue(sleep) >= 0, "input wakes dozing pet");
        }
    }

    private static void CheckWheelInput(Assembly app, HwndSource host, FrameworkElement scene)
    {
        const BindingFlags privateInstance = BindingFlags.Instance | BindingFlags.NonPublic;
        Type sceneType = scene.GetType();
        MethodInfo scroll = sceneType.GetMethod("ScrollMouse");
        MethodInfo mouseHand = sceneType.GetMethod("MouseHand", privateInstance);
        Type inputType = app.GetType("WheekKeys.DesktopInput", true);
        Type packetType = inputType.GetNestedType("RawMouse", BindingFlags.NonPublic);
        MethodInfo process = inputType.GetMethod("ProcessMouse", privateInstance);
        int clicks = 0;
        int wheelEvents = 0;
        Action<int> onWheel = delegate(int delta) { wheelEvents++; scroll.Invoke(scene, new object[] { delta }); };
        using (var input = (IDisposable)Activator.CreateInstance(inputType, new object[] {
            host, new Action<int, bool>(delegate { }), new Action<bool>(delegate { clicks++; }),
            new Action<double, double>(delegate { }), onWheel }))
        {
            object packet = Activator.CreateInstance(packetType);
            packetType.GetField("ButtonFlags").SetValue(packet, (ushort)0x0400);
            FieldInfo deltaField = packetType.GetField("WheelDelta");
            deltaField.SetValue(packet, (short)15);
            process.Invoke(input, new object[] { IntPtr.Zero, packet });
            Check(((DispatcherTimer)Field(scene, "animation")).IsEnabled, "wheel wakes animation");
            sceneType.GetField("mouseGrip", privateInstance).SetValue(scene, 1.0);
            Point start = new Point(183, 201);
            Point up = (Point)mouseHand.Invoke(scene, new object[] { start, (double)Field(scene, "lastScroll") + 100 });
            deltaField.SetValue(packet, (short)-120);
            process.Invoke(input, new object[] { IntPtr.Zero, packet });
            Point down = (Point)mouseHand.Invoke(scene, new object[] { start, (double)Field(scene, "lastScroll") + 100 });
            deltaField.SetValue(packet, (short)0);
            process.Invoke(input, new object[] { IntPtr.Zero, packet });
            Check(up.Y < down.Y && wheelEvents == 2 && clicks == 0, "signed wheel movement without clicks");
        }
    }

    private static void CheckNetworkCompatibility(Assembly assembly)
    {
        Type skinType = assembly.GetType("WheekKeys.PetSkin", true);
        Type peerType = assembly.GetType("WheekKeys.LocalPeers", true);
        object peer = Activator.CreateInstance(peerType);
        try
        {
            MethodInfo read = peerType.GetMethod("ReadPeer", BindingFlags.Instance | BindingFlags.NonPublic);
            string session = "1234567890abcdef1234567890abcdef";
            string[] nativeIds = { "tricolor", "californian", "gold-white", "teddy", "silver-agouti", "longhair" };
            foreach (object skin in (Array)skinType.GetField("All").GetValue(null))
            {
                string id = (string)skinType.GetField("NetworkId").GetValue(skin);
                Check(Array.IndexOf(nativeIds, id) >= 0, "legacy-compatible wire skin " + id);
                read.Invoke(peer, new object[] { "WK1|" + session + "|" + id + "|12345|6789", 10.0 });
            }
            IDictionary members = (IDictionary)Field(peer, "peers");
            Check(members.Count == 1, "peer recognized");
            object member = members[session];
            Check((long)member.GetType().GetField("Keys").GetValue(member) == 12345
                && (long)member.GetType().GetField("Clicks").GetValue(member) == 6789, "peer counters");
            read.Invoke(peer, new object[] { "WK1|" + session + "|longhair|12345|6789", 10.05 });
            object peerSkin = member.GetType().GetField("Skin").GetValue(member);
            Check((string)skinType.GetField("Id").GetValue(peerSkin) == "pixel-longhair-gold-white", "legacy peer skin mapped");
            foreach (string id in new[] { "prone-tricolor", "prone-black-white", "prone-golden-white", "prone-cream", "prone-californian", "prone-teddy", "prone-silver-agouti", "prone-longhair" })
            {
                read.Invoke(peer, new object[] { "WS1|" + session + "|" + id + "|1", 10.1 });
                Check((string)skinType.GetField("Id").GetValue(member.GetType().GetField("Skin").GetValue(member)) == id, "exact prone peer " + id);
            }
            foreach (string legacyId in nativeIds)
            {
                read.Invoke(peer, new object[] { "WS1|" + session + "|drawn-" + legacyId + "|1", 10.1 });
                object actual = member.GetType().GetField("Skin").GetValue(member);
                object expected = skinType.GetMethod("FromId").Invoke(null, new object[] { legacyId });
                Check((string)skinType.GetField("Id").GetValue(actual) == (string)skinType.GetField("Id").GetValue(expected), "old drawn peer " + legacyId);
            }
            object beforeUnknown = member.GetType().GetField("Skin").GetValue(member);
            read.Invoke(peer, new object[] { "WS1|" + session + "|drawn-unknown|1", 10.4 });
            Check(Object.ReferenceEquals(beforeUnknown, member.GetType().GetField("Skin").GetValue(member)), "unknown appearance ignored");
            read.Invoke(peer, new object[] { "WK1|" + session + "|unknown|0|0", 10.5 });
            Check((long)member.GetType().GetField("Keys").GetValue(member) == 12345, "unknown skin packet ignored");
            string encoded = (string)assembly.GetType("WheekKeys.PetName").GetMethod("Encode").Invoke(null, new object[] { "测试豚鼠" });
            read.Invoke(peer, new object[] { "WN1|" + session + "|" + encoded, 11.0 });
            Check((string)member.GetType().GetField("Nickname").GetValue(member) == "测试豚鼠", "peer nickname");
            Check(!(bool)peerType.GetProperty("Enabled").GetValue(peer, null), "no real network started");
        }
        finally { ((IDisposable)peer).Dispose(); }
    }
}
