// Heroic Save Sync setup app (HeroicSaveSync-Setup.exe)
//  - Finds the cloud folders on this PC (OneDrive / Dropbox / Google Drive / iCloud) and shows them as cards to click.
//  - The choice is saved in the cloud folder (HeroicSaveSync.config.json) and on this PC
//    (%APPDATA%\HeroicSaveSync\config.json). On another PC the saved choice is found and mapped to that PC's paths.
//  - The sync tools (scripts, hook) are embedded, so they can be installed into any folder.
//  - Korean / English UI (follows Windows; switch at the top right, saved per PC).
//  Build: setup\Build-Setup.ps1  (C# 5 / .NET Framework 4, compiled with the csc.exe that ships with Windows)
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Heroic Save Sync Setup")]
[assembly: AssemblyProduct("Heroic Save Sync")]

namespace HeroicSaveSyncSetup
{
    class CloudOption
    {
        public string Id;      // OneDrive, OneDriveBusiness, Dropbox, GoogleDrive, iCloud, Custom
        public string Name;
        public string Root;    // cloud folder found on this PC (null if none)
        public string Note;
    }

    // ------------------------------------------------------------ strings (Korean / English)
    static class Tr
    {
        public static string Lang = "en";
        public static string Font { get { return Lang == "ko" ? "Malgun Gothic" : "Segoe UI"; } }
        static readonly Dictionary<string, string[]> M = new Dictionary<string, string[]>
        {
            { "title",            new[] { "Heroic 세이브 동기화 설정", "Heroic Save Sync Setup" } },
            { "langSwitch",       new[] { "English", "한국어" } },
            { "heroicMissing",    new[] { "⚠ Heroic Games Launcher 가 설치되어 있지 않습니다. heroicgameslauncher.com 에서 설치하고 한 번 실행하세요. (클릭하면 사이트 열기)",
                                          "⚠ Heroic Games Launcher isn't installed. Install it from heroicgameslauncher.com and run it once. (Click to open the site.)" } },
            { "heroicLine",       new[] { "Heroic: {0}   ·   이 PC: {1}", "Heroic: {0}   ·   This PC: {1}" } },
            { "heroicInstalled",  new[] { "설치됨", "installed" } },
            { "section1",         new[] { "1.  세이브를 저장할 클라우드", "1.  Where to keep your saves" } },
            { "section2",         new[] { "2.  클라우드 안의 폴더 이름  (모든 PC에서 같게)", "2.  Folder name in the cloud  (use the same name on every PC)" } },
            { "pathNone",         new[] { "저장 위치를 고르세요", "Choose a location" } },
            { "path",             new[] { "저장 위치:  {0}", "Location:  {0}" } },
            { "btnInstall",       new[] { "설치 / 업데이트", "Install / Update" } },
            { "btnUninstall",     new[] { "이 PC에서 제거", "Remove from this PC" } },
            { "btnClose",         new[] { "닫기", "Close" } },
            { "notFound",         new[] { "이 PC에서 찾지 못함 (설치되어 있지 않음)", "Not found on this PC (not installed)" } },
            { "odBizName",        new[] { "OneDrive (회사/학교)", "OneDrive (work or school)" } },
            { "odBizNote",        new[] { "회사 계정은 관리 정책에 따라 동기화가 제한될 수 있습니다", "Work accounts may restrict syncing, depending on your organization's policy" } },
            { "gdNote",           new[] { "'파일 미러링' 모드를 권장합니다 (스트리밍 모드는 게임 시작이 느려질 수 있음)", "\"Mirror files\" mode is recommended (\"Stream files\" can slow down game launches)" } },
            { "customTitle",      new[] { "다른 폴더 직접 선택", "Choose another folder" } },
            { "customSub",        new[] { "클릭해서 폴더를 고릅니다 (NAS, USB 등)", "Click to pick a folder (NAS, USB drive, etc.)" } },
            { "customName",       new[] { "직접 선택한 폴더", "Custom folder" } },
            { "folderDialog",     new[] { "세이브와 동기화 도구를 저장할 폴더를 고르세요", "Choose a folder for your saves and the sync tools" } },
            { "info.configured",  new[] { "이 PC는 이미 설정되어 있습니다.  지금 위치: {0}\n[설치 / 업데이트]를 누르면 도구를 최신으로 갱신합니다. 위치를 바꾸려면 아래에서 다른 곳을 고르세요 (기존 세이브는 새 위치로 복사됩니다).",
                                          "This PC is already set up.  Current location: {0}\nClick Install / Update to refresh the tools. To move somewhere else, pick a new location below (your existing saves are copied there)." } },
            { "info.sharedCustom",new[] { "다른 PC({0})에서 저장한 설정을 찾았습니다: 직접 선택한 폴더 {1}\n이 PC에서도 같은 폴더를 고르세요.",
                                          "Found settings from another PC ({0}): custom folder {1}\nChoose the same folder on this PC." } },
            { "info.shared",      new[] { "다른 PC({0})에서 저장한 설정을 찾았습니다: {1} · {2}\n이 PC에서는 아래 위치를 사용합니다. 맞으면 [설치 / 업데이트]를 누르세요.",
                                          "Found settings from another PC ({0}): {1} · {2}\nThis PC will use the location below. If it looks right, click Install / Update." } },
            { "info.sharedMissing",new[]{ "다른 PC({0})는 {1} 를 사용하지만, 이 PC에서 찾지 못했습니다.\n해당 클라우드 앱을 설치하고 다시 실행하거나, 다른 위치를 고르세요.",
                                          "Another PC ({0}) uses {1}, but it wasn't found on this PC.\nInstall that cloud app and run setup again, or choose a different location." } },
            { "info.exeDir",      new[] { "이 폴더에 동기화 도구가 있습니다: {0}\n이 PC에서도 이 폴더를 쓰려면 [설치 / 업데이트]를 누르세요.",
                                          "The sync tools are already in this folder: {0}\nTo use it on this PC too, click Install / Update." } },
            { "info.first",       new[] { "처음 설정입니다. 세이브를 저장할 클라우드를 고르세요.\n다른 PC에서도 같은 클라우드와 폴더 이름을 고르면 세이브가 이어집니다.",
                                          "First-time setup: choose where to keep your saves.\nPick the same cloud and folder name on your other PCs to share saves between them." } },
            { "installing",       new[] { "설치하는 중입니다… 잠시 기다리세요.", "Installing… please wait." } },
            { "log.location",     new[] { "저장 위치: {0}", "Location: {0}" } },
            { "log.ludCopy",      new[] { "Ludusavi 복사: {0}", "Copied Ludusavi from {0}" } },
            { "log.selfCopy",     new[] { "설정 프로그램 복사: {0}", "Copied the setup app to {0}" } },
            { "log.copySaves",    new[] { "기존 세이브 복사: {0} → {1} (원본은 그대로 둠)", "Copying existing saves: {0} → {1} (originals are kept)" } },
            { "log.configSaved",  new[] { "설정 저장: {0}", "Saved settings: {0}" } },
            { "log.deferred",     new[] { "Heroic 이 실행 중이라 Heroic 을 종료하면 등록이 자동으로 적용됩니다.", "Heroic is running, so the hook is registered automatically once Heroic closes." } },
            { "log.error",        new[] { "오류: {0}", "Error: {0}" } },
            { "log.restartHeroic",new[] { "Heroic 다시 실행", "Restarted Heroic" } },
            { "log.restartFail",  new[] { "Heroic 다시 실행 실패: {0}", "Couldn't restart Heroic: {0}" } },
            { "log.toolsCurrent", new[] { "동기화 도구가 이미 최신입니다 ({0})", "Sync tools are already up to date ({0})" } },
            { "log.toolsInstalled",new[]{ "동기화 도구 설치: {0} (버전 {1}{2})", "Installed sync tools: {0} (version {1}{2})" } },
            { "log.prevVer",      new[] { ", 이전 {0}", ", was {0}" } },
            { "log.skipped",      new[] { "  건너뜀(사용 중): {0} - {1}", "  Skipped (in use): {0} - {1}" } },
            { "done.deferred",    new[] { "설치했습니다. Heroic 을 종료하면 동기화 등록이 자동으로 적용됩니다.", "Installed. The hook is registered automatically the next time Heroic closes." } },
            { "done.ok",          new[] { "설치 완료. 이제 Heroic 에서 게임을 시작하거나 종료하면 세이브가 {0} 와 동기화됩니다.", "All set. Your saves now sync with {0} whenever you start or quit a game in Heroic." } },
            { "err.script",       new[] { "설치 스크립트가 오류로 끝났습니다 (코드 {0}). 아래 기록을 확인하세요.", "The install script failed (code {0}). See the log below." } },
            { "err.install",      new[] { "설치 중 오류가 발생했습니다. 아래 기록을 확인하세요.", "Something went wrong during setup. See the log below." } },
            { "heroicRunning.install", new[] { "Heroic 이 실행 중입니다.\n동기화를 등록하려면 Heroic 을 잠시 종료했다가 다시 실행해야 합니다.\n\n지금 종료할까요?\n(게임을 다운로드하거나 플레이 중이면 [아니요] - Heroic 을 끄면 자동으로 적용됩니다)",
                                               "Heroic is running.\nIt needs to close and restart to register the sync hook.\n\nClose it now?\n(Choose No if you're downloading or playing – the change is applied automatically when Heroic closes.)" } },
            { "heroicRunning.remove",  new[] { "Heroic 이 실행 중입니다.\n동기화 등록을 지우려면 Heroic 을 잠시 종료했다가 다시 실행해야 합니다.\n\n지금 종료할까요?",
                                               "Heroic is running.\nIt needs to close and restart to remove the sync hook.\n\nClose it now?" } },
            { "noHeroicDir",      new[] { "Heroic 설정 폴더가 없습니다.\nHeroic 을 설치하고 한 번 실행한 뒤 다시 시도하세요.", "Heroic's settings folder wasn't found.\nInstall Heroic, run it once, then try again." } },
            { "uninstallConfirm", new[] { "이 PC에서 세이브 동기화를 끕니다.\n(Heroic 등록과 로그온 작업만 제거하고, 클라우드에 있는 세이브와 도구는 그대로 둡니다)\n\n계속할까요?",
                                          "Turn off save sync on this PC?\n(This only removes the Heroic hook and the logon task. Saves and tools in the cloud stay where they are.)" } },
            { "closeHeroicFirst", new[] { "Heroic 을 종료한 뒤 다시 시도하세요.", "Close Heroic and try again." } },
            { "uninstalled",      new[] { "이 PC에서 동기화를 껐습니다. 클라우드의 세이브는 그대로 있습니다.", "Save sync is off on this PC. Your saves in the cloud are untouched." } },
            { "uninstallErr",     new[] { "제거 중 오류가 있었습니다 (코드 {0}).", "Removal finished with errors (code {0})." } },
            { "uninstallErr2",    new[] { "제거 중 오류가 발생했습니다.", "Something went wrong during removal." } },
        };

        public static string T(string key, params object[] a)
        {
            string[] p;
            if (!M.TryGetValue(key, out p)) return key;
            string s = Lang == "ko" ? p[0] : p[1];
            return a != null && a.Length > 0 ? string.Format(s, a) : s;
        }

        public static void Init(string localConfigPath)
        {
            string pref = Util.Str(Util.ReadJson(localConfigPath), "language");
            if (pref == "ko" || pref == "en") { Lang = pref; return; }
            // Korean if the display language, region format or system (non-Unicode) locale is Korean
            bool ko = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ko" || CultureInfo.CurrentCulture.TwoLetterISOLanguageName == "ko" ||
                      CultureInfo.InstalledUICulture.TwoLetterISOLanguageName == "ko" || Encoding.Default.CodePage == 949;
            Lang = ko ? "ko" : "en";
        }

        public static void Save(string localConfigPath, string lang)
        {
            Dictionary<string, object> lc = Util.ReadJson(localConfigPath) ?? new Dictionary<string, object>();
            lc["language"] = lang;
            Util.WriteJson(localConfigPath, lc);
            Lang = lang;
        }
    }

    static class Util
    {
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();

        public static readonly JavaScriptSerializer Json = new JavaScriptSerializer();

        public static string Norm(string p)
        {
            if (string.IsNullOrEmpty(p)) return null;
            try { return Path.GetFullPath(p).TrimEnd('\\'); } catch { return p.TrimEnd('\\'); }
        }

        public static bool Same(string a, string b)
        {
            a = Norm(a); b = Norm(b);
            return a != null && b != null && string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
        }

        public static bool Under(string path, string root)
        {
            path = Norm(path); root = Norm(root);
            if (path == null || root == null) return false;
            return string.Equals(path, root, StringComparison.OrdinalIgnoreCase) ||
                   path.StartsWith(root + "\\", StringComparison.OrdinalIgnoreCase);
        }

        public static Dictionary<string, object> ReadJson(string file)
        {
            try
            {
                if (!File.Exists(file)) return null;
                return Json.Deserialize<Dictionary<string, object>>(File.ReadAllText(file, Encoding.UTF8));
            }
            catch { return null; }
        }

        public static void WriteJson(string file, Dictionary<string, object> obj)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            string tmp = file + ".tmp-" + Environment.MachineName;
            File.WriteAllText(tmp, Json.Serialize(obj), new UTF8Encoding(false));
            if (File.Exists(file)) File.Delete(file);
            File.Move(tmp, file);
        }

        public static string Str(Dictionary<string, object> d, string key)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v) && v != null) return v.ToString();
            return null;
        }
    }

    static class Cloud
    {
        static string Env(string n) { string v = Environment.GetEnvironmentVariable(n); return string.IsNullOrEmpty(v) ? null : v; }

        static string Reg(string key, string val)
        {
            try { using (RegistryKey k = Registry.CurrentUser.OpenSubKey(key)) { if (k == null) return null; object o = k.GetValue(val); return o == null ? null : o.ToString(); } }
            catch { return null; }
        }

        static string FirstDir(params string[] cands)
        {
            foreach (string c in cands) if (!string.IsNullOrEmpty(c) && Directory.Exists(c)) return Util.Norm(c);
            return null;
        }

        static string Dropbox()
        {
            string[] files = {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Dropbox\info.json"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Dropbox\info.json") };
            foreach (string f in files)
            {
                Dictionary<string, object> j = Util.ReadJson(f);
                if (j == null) continue;
                foreach (string acct in new[] { "personal", "business" })
                {
                    object o;
                    if (j.TryGetValue(acct, out o) && o is Dictionary<string, object>)
                    {
                        string p = Util.Str((Dictionary<string, object>)o, "path");
                        if (p != null && Directory.Exists(p)) return Util.Norm(p);
                    }
                }
            }
            return FirstDir(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Dropbox"));
        }

        static string GoogleDrive()
        {
            string[] names = { "내 드라이브", "My Drive" };
            try
            {
                foreach (DriveInfo d in DriveInfo.GetDrives())
                {
                    if (d.DriveType != DriveType.Fixed && d.DriveType != DriveType.Network) continue;
                    bool ready = false; try { ready = d.IsReady; } catch { }
                    if (!ready) continue;
                    foreach (string n in names)
                    {
                        string p = Path.Combine(d.RootDirectory.FullName, n);
                        if (Directory.Exists(p)) return Util.Norm(p);
                    }
                }
            }
            catch { }
            string up = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            return FirstDir(Path.Combine(up, "내 드라이브"), Path.Combine(up, "My Drive"), Path.Combine(up, "Google Drive"));
        }

        public static List<CloudOption> Detect()
        {
            List<CloudOption> list = new List<CloudOption>();
            string od = FirstDir(Reg(@"Software\Microsoft\OneDrive\Accounts\Personal", "UserFolder"), Env("OneDriveConsumer"));
            string odb = FirstDir(Reg(@"Software\Microsoft\OneDrive\Accounts\Business1", "UserFolder"), Env("OneDriveCommercial"));
            if (od == null && odb == null) od = FirstDir(Env("OneDrive"));
            list.Add(new CloudOption { Id = "OneDrive", Name = "OneDrive", Root = od });
            if (odb != null && !Util.Same(odb, od)) list.Add(new CloudOption { Id = "OneDriveBusiness", Name = Tr.T("odBizName"), Root = odb, Note = Tr.T("odBizNote") });
            list.Add(new CloudOption { Id = "Dropbox", Name = "Dropbox", Root = Dropbox() });
            list.Add(new CloudOption { Id = "GoogleDrive", Name = "Google Drive", Root = GoogleDrive(), Note = Tr.T("gdNote") });
            string icloud = FirstDir(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "iCloudDrive"));
            if (icloud != null) list.Add(new CloudOption { Id = "iCloud", Name = "iCloud Drive", Root = icloud });
            return list;
        }
    }

    // Large card picked with a click
    class Card : TableLayoutPanel
    {
        public object Value;
        bool selected, hover;
        Label t1, t2;
        public event EventHandler Picked;

        public Card(string title, string sub, int width, Func<int, int> S)
        {
            ColumnCount = 1; AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;
            MinimumSize = new Size(width, S(50)); MaximumSize = new Size(width, 0);
            Padding = new Padding(S(14), S(9), S(14), S(9)); Margin = new Padding(0, 0, 0, S(8));
            Cursor = Cursors.Hand; DoubleBuffered = true;
            t1 = MkLabel(title, 11.5f, FontStyle.Bold, width - S(30));
            Controls.Add(t1);
            t2 = MkLabel(sub ?? "", 9f, FontStyle.Regular, width - S(30));
            t2.Margin = new Padding(0, S(2), 0, 0); t2.Visible = !string.IsNullOrEmpty(sub);
            Controls.Add(t2);
            foreach (Control c in new Control[] { this, t1, t2 })
            {
                c.MouseUp += OnUp;
                c.MouseEnter += delegate { hover = true; Look(); };
                c.MouseLeave += delegate { hover = false; Look(); };
            }
            Look();
        }

        static Label MkLabel(string text, float size, FontStyle st, int w)
        {
            Label l = new Label();
            l.Text = text; l.AutoSize = true; l.BackColor = Color.Transparent; l.Cursor = Cursors.Hand;
            l.MaximumSize = new Size(w, 0); l.MinimumSize = new Size(w, 0);
            l.Font = new Font(Tr.Font, size, st); l.Margin = new Padding(0);
            return l;
        }

        public string Sub { set { t2.Text = value ?? ""; t2.Visible = !string.IsNullOrEmpty(value); } }
        public bool Selected { get { return selected; } set { selected = value; Look(); } }

        void OnUp(object s, MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left && Enabled && Picked != null) Picked(this, EventArgs.Empty);
        }

        protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); Look(); }

        void Look()
        {
            BackColor = !Enabled ? Color.FromArgb(250, 250, 250)
                      : selected ? Color.FromArgb(226, 240, 255)
                      : hover ? Color.FromArgb(234, 234, 234) : Color.FromArgb(246, 246, 246);
            t1.ForeColor = !Enabled ? Color.FromArgb(160, 160, 160) : selected ? Color.FromArgb(0, 84, 166) : Color.FromArgb(40, 40, 40);
            t2.ForeColor = !Enabled ? Color.FromArgb(170, 170, 170) : Color.FromArgb(90, 90, 90);
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            int bw = selected ? 3 : 1;
            using (Pen p = new Pen(selected ? Color.FromArgb(0, 120, 215) : Color.FromArgb(205, 205, 205), bw))
                e.Graphics.DrawRectangle(p, bw / 2, bw / 2, Width - bw, Height - bw);
        }
    }

    class MainForm : Form
    {
        const string SharedConfigName = "HeroicSaveSync.config.json";
        const string SetupExeName = "HeroicSaveSync-Setup.exe";
        public static readonly string LocalConfigPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"HeroicSaveSync\config.json");

        public bool RestartRequested;
        readonly float scale;
        int S(int v) { return (int)(v * scale); }

        List<CloudOption> options;
        CloudOption selectedOpt;
        string customRoot;
        string oldRoot;                 // location this PC used so far (if any)
        string exeDir = Path.GetDirectoryName(Application.ExecutablePath);

        Label lblInfo, lblPath, lblHeroic;
        FlowLayoutPanel cardPanel;
        TextBox txtFolder, txtLog;
        Button btnInstall, btnUninstall, btnClose;
        LinkLabel lnkLang;
        List<Card> cards = new List<Card>();
        Card customCard;
        bool busy;
        readonly bool simulateNewPc;   // test switch /newpc: ignore this PC's existing setup and preview it like a new PC (install disabled)

        public MainForm(bool newPc)
        {
            simulateNewPc = newPc;
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) scale = g.DpiX / 96f;
            Text = Tr.T("title");
            Font = new Font(Tr.Font, 10f);
            BackColor = Color.White;
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Padding = new Padding(S(24), S(12), S(24), S(18));
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            int W = S(640);
            TableLayoutPanel t = new TableLayoutPanel();
            t.ColumnCount = 1; t.AutoSize = true; t.AutoSizeMode = AutoSizeMode.GrowAndShrink; t.Dock = DockStyle.Fill;
            Controls.Add(t);

            lnkLang = new LinkLabel();
            lnkLang.Text = Tr.T("langSwitch"); lnkLang.AutoSize = true;
            lnkLang.Font = new Font(Tr.Font, 10f);
            lnkLang.Anchor = AnchorStyles.Right; lnkLang.Margin = new Padding(0);
            lnkLang.LinkBehavior = LinkBehavior.HoverUnderline;
            lnkLang.LinkClicked += delegate
            {
                if (busy) return;
                Tr.Save(LocalConfigPath, Tr.Lang == "ko" ? "en" : "ko");
                RestartRequested = true;
                Close();
            };
            t.Controls.Add(lnkLang);

            Lbl(t, Tr.T("title"), 16, FontStyle.Bold, Color.FromArgb(30, 30, 30), 0, W);
            lblHeroic = Lbl(t, "", 10, FontStyle.Regular, Color.FromArgb(90, 90, 90), 4, W);
            lblInfo = Lbl(t, "", 10.5f, FontStyle.Regular, Color.FromArgb(40, 40, 40), 10, W);

            Lbl(t, Tr.T("section1"), 11.5f, FontStyle.Bold, Color.FromArgb(30, 30, 30), 16, W);
            cardPanel = new FlowLayoutPanel();
            cardPanel.FlowDirection = FlowDirection.TopDown; cardPanel.WrapContents = false;
            cardPanel.AutoSize = true; cardPanel.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            cardPanel.Margin = new Padding(0, S(8), 0, 0);
            t.Controls.Add(cardPanel);

            Lbl(t, Tr.T("section2"), 11.5f, FontStyle.Bold, Color.FromArgb(30, 30, 30), 8, W);
            txtFolder = new TextBox();
            txtFolder.Font = new Font(Tr.Font, 11f); txtFolder.Width = S(260);
            txtFolder.Margin = new Padding(0, S(6), 0, 0);
            txtFolder.TextChanged += delegate { UpdatePath(); };
            t.Controls.Add(txtFolder);

            lblPath = Lbl(t, "", 10.5f, FontStyle.Bold, Color.FromArgb(0, 84, 166), 12, W);

            FlowLayoutPanel actions = new FlowLayoutPanel();
            actions.FlowDirection = FlowDirection.LeftToRight; actions.AutoSize = true; actions.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            actions.Margin = new Padding(0, S(16), 0, 0);
            btnInstall = Btn(actions, Tr.T("btnInstall"), true);
            btnUninstall = Btn(actions, Tr.T("btnUninstall"), false);
            btnClose = Btn(actions, Tr.T("btnClose"), false);
            btnInstall.Click += delegate { StartInstall(); };
            btnUninstall.Click += delegate { StartUninstall(); };
            btnClose.Click += delegate { Close(); };
            t.Controls.Add(actions);

            txtLog = new TextBox();
            txtLog.Multiline = true; txtLog.ReadOnly = true; txtLog.ScrollBars = ScrollBars.Vertical;
            txtLog.BackColor = Color.FromArgb(248, 248, 248); txtLog.BorderStyle = BorderStyle.FixedSingle;
            txtLog.Font = new Font(Tr.Font, 9f);
            txtLog.Size = new Size(W, S(170)); txtLog.Margin = new Padding(0, S(14), 0, 0);
            txtLog.Visible = false;
            t.Controls.Add(txtLog);

            FormClosing += delegate(object s, FormClosingEventArgs e) { if (busy) e.Cancel = true; };
            Shown += delegate { ActiveControl = null; };
            LoadState(W);
        }

        Label Lbl(Control parent, string text, float size, FontStyle st, Color c, int top, int w)
        {
            Label l = new Label();
            l.Text = text; l.AutoSize = true; l.ForeColor = c;
            l.MaximumSize = new Size(w, 0); l.MinimumSize = new Size(w, 0);
            l.Font = new Font(Tr.Font, size, st);
            l.Margin = new Padding(0, S(top), 0, 0);
            parent.Controls.Add(l);
            return l;
        }

        Button Btn(Control parent, string text, bool primary)
        {
            Button b = new Button();
            b.Text = text; b.AutoSize = true; b.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            b.Padding = new Padding(S(14), S(7), S(14), S(7)); b.Margin = new Padding(0, 0, S(10), 0);
            b.Font = new Font(Tr.Font, 11f, primary ? FontStyle.Bold : FontStyle.Regular);
            b.FlatStyle = FlatStyle.Flat; b.Cursor = Cursors.Hand; b.TabStop = false;
            EventHandler style = delegate
            {
                bool on = b.Enabled;
                b.FlatAppearance.BorderColor = !on ? Color.FromArgb(215, 215, 215) : primary ? Color.FromArgb(0, 103, 192) : Color.FromArgb(190, 190, 190);
                b.BackColor = !on ? Color.FromArgb(238, 238, 238) : primary ? Color.FromArgb(0, 120, 215) : Color.FromArgb(244, 244, 244);
                b.ForeColor = !on ? Color.FromArgb(160, 160, 160) : primary ? Color.White : Color.FromArgb(40, 40, 40);
            };
            b.EnabledChanged += style; style(b, EventArgs.Empty);
            parent.Controls.Add(b);
            return b;
        }

        // ------------------------------------------------------------ current state
        static string HeroicExe()
        {
            string[] c = {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Heroic\Heroic.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\heroic\Heroic.exe") };
            foreach (string p in c) if (File.Exists(p)) return p;
            return null;
        }

        static string HeroicDir() { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "heroic"); }

        // Location currently in use, from the hook path registered in Heroic (covers PCs set up before the setup app existed)
        static string RootFromHeroicHook()
        {
            try
            {
                string f = Path.Combine(HeroicDir(), "config.json");
                if (!File.Exists(f)) return null;
                Match m = Regex.Match(File.ReadAllText(f, Encoding.UTF8), "\"beforeLaunchScriptPath\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"");
                if (!m.Success) return null;
                string p = m.Groups[1].Value.Replace("\\\\", "\\");
                if (!p.EndsWith("HeroicSaveSyncHook.exe", StringComparison.OrdinalIgnoreCase)) return null;
                return Util.Norm(Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(p))));
            }
            catch { return null; }
        }

        CloudOption OptionFor(string root, out string rel)
        {
            rel = null;
            CloudOption best = null;
            foreach (CloudOption o in options)
            {
                if (o.Root == null || !Util.Under(root, o.Root)) continue;
                if (best == null || o.Root.Length > best.Root.Length) best = o;
            }
            if (best != null) rel = Util.Norm(root).Length > best.Root.Length ? Util.Norm(root).Substring(best.Root.Length).TrimStart('\\') : "";
            return best;
        }

        string FindSharedConfig()
        {
            List<string> cands = new List<string>();
            cands.Add(Path.Combine(exeDir, SharedConfigName));
            foreach (CloudOption o in options)
            {
                if (o.Root == null) continue;
                cands.Add(Path.Combine(o.Root, @"GameSaves\" + SharedConfigName));
                try { foreach (string d in Directory.GetDirectories(o.Root)) cands.Add(Path.Combine(d, SharedConfigName)); } catch { }
            }
            foreach (string c in cands) if (File.Exists(c)) return c;
            return null;
        }

        static string ServiceName(string id, List<CloudOption> opts)
        {
            CloudOption o = opts.Find(x => x.Id == id);
            if (o != null) return o.Name;
            switch (id)
            {
                case "OneDriveBusiness": return Tr.T("odBizName");
                case "GoogleDrive": return "Google Drive";
                case "iCloud": return "iCloud Drive";
                case "Custom": return Tr.T("customName");
                default: return id;
            }
        }

        void LoadState(int W)
        {
            options = Cloud.Detect();
            foreach (CloudOption o in options)
            {
                Card c = new Card(o.Name, null, W, S);
                c.Value = o;
                if (o.Root == null) { c.Sub = Tr.T("notFound"); c.Enabled = false; }
                else c.Sub = o.Root + (o.Note != null ? "\n" + o.Note : "");
                c.Picked += delegate(object s, EventArgs e) { Pick((Card)s); };
                cards.Add(c); cardPanel.Controls.Add(c);
            }
            customCard = new Card(Tr.T("customTitle"), Tr.T("customSub"), W, S);
            customCard.Value = new CloudOption { Id = "Custom", Name = Tr.T("customName") };
            customCard.Picked += delegate
            {
                using (FolderBrowserDialog d = new FolderBrowserDialog())
                {
                    d.Description = Tr.T("folderDialog");
                    if (customRoot != null && Directory.Exists(customRoot)) d.SelectedPath = customRoot;
                    if (d.ShowDialog(this) != DialogResult.OK) return;
                    customRoot = Util.Norm(d.SelectedPath);
                }
                customCard.Sub = customRoot;
                Pick(customCard);
            };
            cards.Add(customCard); cardPanel.Controls.Add(customCard);

            string heroic = HeroicExe();
            if (heroic == null && !Directory.Exists(HeroicDir()))
            {
                lblHeroic.Text = Tr.T("heroicMissing");
                lblHeroic.ForeColor = Color.FromArgb(190, 110, 0);
                lblHeroic.Cursor = Cursors.Hand;
                lblHeroic.Click += delegate { try { Process.Start("https://heroicgameslauncher.com/"); } catch { } };
            }
            else lblHeroic.Text = Tr.T("heroicLine", heroic ?? Tr.T("heroicInstalled"), Environment.MachineName);

            // 1) this PC's settings -> 2) hook registered in Heroic -> 3) settings saved in the cloud -> 4) the folder this exe is in -> 5) default
            Dictionary<string, object> local = simulateNewPc ? null : Util.ReadJson(LocalConfigPath);
            string localRoot = Util.Str(local, "root");
            string hookRoot = simulateNewPc ? null : RootFromHeroicHook();
            oldRoot = (localRoot != null && Directory.Exists(localRoot)) ? localRoot : (hookRoot != null && Directory.Exists(hookRoot) ? hookRoot : null);

            string info;
            string preRoot = null, preService = null, preRel = null;
            if (oldRoot != null)
            {
                preRoot = oldRoot;
                info = Tr.T("info.configured", oldRoot);
            }
            else
            {
                Dictionary<string, object> sc = Util.ReadJson(FindSharedConfig());
                if (sc != null)
                {
                    preService = Util.Str(sc, "service"); preRel = Util.Str(sc, "relativePath");
                    string by = Util.Str(sc, "savedBy");
                    CloudOption so = options.Find(o => o.Id == preService);
                    if (preService == "Custom")
                    {
                        string cp = Util.Str(sc, "customPath");
                        if (cp != null && Directory.Exists(cp)) preRoot = cp;
                        info = Tr.T("info.sharedCustom", by, cp);
                    }
                    else if (so != null && so.Root != null)
                    {
                        preRoot = string.IsNullOrEmpty(preRel) ? so.Root : Path.Combine(so.Root, preRel);
                        info = Tr.T("info.shared", by, so.Name, preRel ?? "");
                    }
                    else info = Tr.T("info.sharedMissing", by, ServiceName(preService, options));
                }
                else if (File.Exists(Path.Combine(exeDir, @"Tools\HeroicSaveSync\HeroicSaveSync.ps1")))
                {
                    preRoot = exeDir;
                    info = Tr.T("info.exeDir", exeDir);
                }
                else info = Tr.T("info.first");
            }
            lblInfo.Text = info;

            Card pre = null; string rel = preRel;
            if (preRoot != null)
            {
                string r2;
                CloudOption po = OptionFor(preRoot, out r2);
                if (po != null) { pre = cards.Find(c => c.Value == po); rel = r2; }
                else { customRoot = preRoot; customCard.Sub = preRoot; pre = customCard; }
            }
            if (pre == null && preService != null) pre = cards.Find(c => ((CloudOption)c.Value).Id == preService && c.Enabled);
            if (pre == null) pre = cards.Find(c => c.Enabled && c != customCard);
            txtFolder.Text = string.IsNullOrEmpty(rel) ? "GameSaves" : rel;
            if (pre != null) Pick(pre);
            btnUninstall.Enabled = oldRoot != null;
            UpdatePath();
        }

        void Pick(Card c)
        {
            foreach (Card x in cards) x.Selected = (x == c);
            selectedOpt = (CloudOption)c.Value;
            txtFolder.Enabled = selectedOpt.Id != "Custom";
            UpdatePath();
        }

        string TargetRoot()
        {
            if (selectedOpt == null) return null;
            if (selectedOpt.Id == "Custom") return customRoot;
            if (selectedOpt.Root == null) return null;
            string f = (txtFolder.Text ?? "").Trim().Trim('\\', '/');
            if (f.IndexOfAny(Path.GetInvalidPathChars()) >= 0) return null;
            return Util.Norm(f.Length == 0 ? selectedOpt.Root : Path.Combine(selectedOpt.Root, f));
        }

        void UpdatePath()
        {
            string r = TargetRoot();
            lblPath.Text = r == null ? Tr.T("pathNone") : Tr.T("path", r);
            btnInstall.Enabled = r != null && !busy && !simulateNewPc;
        }

        // ------------------------------------------------------------ log / progress
        void Log(string m)
        {
            if (InvokeRequired) { BeginInvoke(new Action<string>(Log), m); return; }
            txtLog.Visible = true;
            txtLog.AppendText(m + Environment.NewLine);
        }

        void SetBusy(bool b)
        {
            if (InvokeRequired) { BeginInvoke(new Action<bool>(SetBusy), b); return; }
            busy = b;
            foreach (Card c in cards) if (((CloudOption)c.Value).Root != null || c == customCard) c.Enabled = !b;
            txtFolder.Enabled = !b && selectedOpt != null && selectedOpt.Id != "Custom";
            btnUninstall.Enabled = !b && oldRoot != null;
            btnClose.Enabled = !b;
            lnkLang.Enabled = !b;
            UseWaitCursor = b;
            UpdatePath();
        }

        void Done(string msg, bool ok)
        {
            if (InvokeRequired) { BeginInvoke(new Action<string, bool>(Done), msg, ok); return; }
            lblInfo.Text = (ok ? "✓  " : "✕  ") + msg;
            lblInfo.ForeColor = ok ? Color.FromArgb(20, 130, 60) : Color.FromArgb(190, 30, 30);
            SetBusy(false);
        }

        // ------------------------------------------------------------ close / restart Heroic
        // Returns: null = not running, "" = user declined, path = closed (exe to restart later)
        string CloseHeroicIfRunning(string messageKey)
        {
            Process[] ps = Process.GetProcessesByName("heroic");
            if (ps.Length == 0) return null;
            if (MessageBox.Show(this, Tr.T(messageKey), Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return "";
            string exe = HeroicExe();
            foreach (Process p in ps) { try { p.CloseMainWindow(); } catch { } }
            for (int i = 0; i < 30 && Process.GetProcessesByName("heroic").Length > 0; i++) Thread.Sleep(500);
            foreach (Process p in Process.GetProcessesByName("heroic")) { try { p.Kill(); } catch { } }
            Thread.Sleep(1500);
            return exe ?? "";
        }

        // ------------------------------------------------------------ install
        void StartInstall()
        {
            string root = TargetRoot();
            if (root == null) return;
            if (!Directory.Exists(HeroicDir()))
            {
                MessageBox.Show(this, Tr.T("noHeroicDir"), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            string heroicRestart = CloseHeroicIfRunning("heroicRunning.install");
            CloudOption opt = selectedOpt;
            string folderRel = opt.Id == "Custom" ? null : (txtFolder.Text ?? "").Trim().Trim('\\', '/');
            txtLog.Clear();
            lblInfo.Text = Tr.T("installing");
            lblInfo.ForeColor = Color.FromArgb(40, 40, 40);
            SetBusy(true);
            Thread th = new Thread(delegate()
            {
                try { Install(root, opt, folderRel, heroicRestart); }
                catch (Exception ex) { Log(Tr.T("log.error", ex.Message)); Done(Tr.T("err.install"), false); }
            });
            th.IsBackground = true; th.Start();
        }

        void Install(string root, CloudOption opt, string folderRel, string heroicRestart)
        {
            Log(Tr.T("log.location", root));
            Directory.CreateDirectory(root);
            string toolDir = Path.Combine(root, @"Tools\HeroicSaveSync");
            Directory.CreateDirectory(toolDir);

            // 1) unpack the sync tools (keeps a newer copy if one is already there)
            ExtractPayload(toolDir);

            // 2) Ludusavi / setup app / existing saves
            string ludDst = Path.Combine(root, @"Tools\ludusavi");
            if (!File.Exists(Path.Combine(ludDst, "ludusavi.exe")))
            {
                foreach (string srcRoot in new[] { exeDir, oldRoot })
                {
                    if (srcRoot == null) continue;
                    string src = Path.Combine(srcRoot, @"Tools\ludusavi\ludusavi.exe");
                    if (!File.Exists(src)) continue;
                    Directory.CreateDirectory(ludDst);
                    File.Copy(src, Path.Combine(ludDst, "ludusavi.exe"), true);
                    string vf = Path.Combine(srcRoot, @"Tools\ludusavi\version.txt");
                    if (File.Exists(vf)) File.Copy(vf, Path.Combine(ludDst, "version.txt"), true);
                    Log(Tr.T("log.ludCopy", src));
                    break;
                }
            }
            string selfDst = Path.Combine(root, SetupExeName);
            if (!Util.Same(Application.ExecutablePath, selfDst))
            {
                bool copy = !File.Exists(selfDst) || File.GetLastWriteTimeUtc(selfDst) < File.GetLastWriteTimeUtc(Application.ExecutablePath);
                if (copy) { File.Copy(Application.ExecutablePath, selfDst, true); Log(Tr.T("log.selfCopy", selfDst)); }
            }
            if (oldRoot != null && !Util.Same(oldRoot, root))
            {
                string oldSaves = Path.Combine(oldRoot, "Heroic"), newSaves = Path.Combine(root, "Heroic");
                if (Directory.Exists(oldSaves) && !Directory.Exists(newSaves))
                {
                    Log(Tr.T("log.copySaves", oldSaves, newSaves));
                    CopyDir(oldSaves, newSaves);
                }
            }

            // 3) save settings: cloud folder + this PC (keeps the language preference)
            string sharedPath = Path.Combine(root, SharedConfigName);
            Dictionary<string, object> sc = Util.ReadJson(sharedPath) ?? new Dictionary<string, object>();
            sc["service"] = opt.Id;
            sc["serviceName"] = opt.Name;
            sc["relativePath"] = folderRel;
            sc["customPath"] = opt.Id == "Custom" ? root : null;
            sc["savedBy"] = Environment.MachineName;
            sc["savedAt"] = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss");
            Dictionary<string, object> pcs = (sc.ContainsKey("pcs") ? sc["pcs"] as Dictionary<string, object> : null) ?? new Dictionary<string, object>();
            pcs[Environment.MachineName] = root;
            sc["pcs"] = pcs;
            Util.WriteJson(sharedPath, sc);
            Dictionary<string, object> lc = Util.ReadJson(LocalConfigPath) ?? new Dictionary<string, object>();
            lc["service"] = opt.Id; lc["serviceName"] = opt.Name; lc["root"] = root;
            lc["language"] = Tr.Lang;
            lc["savedAt"] = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss");
            Util.WriteJson(LocalConfigPath, lc);
            Log(Tr.T("log.configSaved", sharedPath));

            // 4) Heroic hook / Ludusavi / logon task
            string inst = Path.Combine(toolDir, "Install-HeroicSaveSync.ps1");
            bool deferred = heroicRestart == "" && Process.GetProcessesByName("heroic").Length > 0;
            if (deferred)
            {
                RunPowerShell(inst, "-Quiet", false);
                Log(Tr.T("log.deferred"));
            }
            else
            {
                int code = RunPowerShell(inst, "", true);
                if (code != 0) { Done(Tr.T("err.script", code), false); RestartHeroic(heroicRestart); return; }
            }
            RestartHeroic(heroicRestart);
            oldRoot = root;
            Done(deferred ? Tr.T("done.deferred") : Tr.T("done.ok", opt.Name), true);
        }

        void RestartHeroic(string exe)
        {
            if (string.IsNullOrEmpty(exe)) return;
            try { Process.Start(exe); Log(Tr.T("log.restartHeroic")); } catch (Exception ex) { Log(Tr.T("log.restartFail", ex.Message)); }
        }

        void ExtractPayload(string toolDir)
        {
            Assembly asm = Assembly.GetExecutingAssembly();
            string embVer = ReadRes(asm, "payload.version").Trim();
            string verFile = Path.Combine(toolDir, "payload.version");
            string curVer = File.Exists(verFile) ? File.ReadAllText(verFile).Trim() : "";
            bool haveScripts = File.Exists(Path.Combine(toolDir, "HeroicSaveSync.ps1"));
            if (haveScripts && string.CompareOrdinal(curVer, embVer) >= 0)
            {
                Log(Tr.T("log.toolsCurrent", curVer));
                return;
            }
            foreach (string name in asm.GetManifestResourceNames())
            {
                if (!name.StartsWith("payload/")) continue;
                string dst = Path.Combine(toolDir, name.Substring(8).Replace('/', '\\'));
                Directory.CreateDirectory(Path.GetDirectoryName(dst));
                try
                {
                    using (Stream s = asm.GetManifestResourceStream(name))
                    using (FileStream f = File.Create(dst)) s.CopyTo(f);
                }
                catch (Exception ex) { Log(Tr.T("log.skipped", name.Substring(8), ex.Message)); }
            }
            File.WriteAllText(verFile, embVer);
            Log(Tr.T("log.toolsInstalled", toolDir, embVer, curVer != "" ? Tr.T("log.prevVer", curVer) : ""));
        }

        static string ReadRes(Assembly asm, string name)
        {
            using (Stream s = asm.GetManifestResourceStream(name))
            {
                if (s == null) return "";
                using (StreamReader r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd();
            }
        }

        static void CopyDir(string src, string dst)
        {
            Directory.CreateDirectory(dst);
            foreach (string f in Directory.GetFiles(src))
            {
                string d = Path.Combine(dst, Path.GetFileName(f));
                File.Copy(f, d, false);
                File.SetLastWriteTimeUtc(d, File.GetLastWriteTimeUtc(f));
            }
            foreach (string d in Directory.GetDirectories(src)) CopyDir(d, Path.Combine(dst, Path.GetFileName(d)));
        }

        // Runs the install script. wait=false starts it hidden and returns immediately.
        int RunPowerShell(string script, string args, bool wait)
        {
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            // -File (with -EncodedCommand the output comes back mixed with CLIXML). The script writes UTF-8 when redirected.
            ProcessStartInfo psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" " + args);
            psi.UseShellExecute = false; psi.CreateNoWindow = true;
            psi.EnvironmentVariables["HSS_LANG"] = Tr.Lang;
            if (!wait) { Process.Start(psi); return 0; }
            psi.RedirectStandardOutput = true; psi.RedirectStandardError = true;
            psi.StandardOutputEncoding = new UTF8Encoding(false); psi.StandardErrorEncoding = new UTF8Encoding(false);
            Process p = new Process(); p.StartInfo = psi;
            p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log("  " + e.Data); };
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log("  ! " + e.Data); };
            p.Start(); p.BeginOutputReadLine(); p.BeginErrorReadLine();
            p.WaitForExit();
            return p.ExitCode;
        }

        // ------------------------------------------------------------ uninstall
        void StartUninstall()
        {
            if (oldRoot == null) return;
            if (MessageBox.Show(this, Tr.T("uninstallConfirm"), Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            string heroicRestart = CloseHeroicIfRunning("heroicRunning.remove");
            if (heroicRestart == "") { MessageBox.Show(this, Tr.T("closeHeroicFirst"), Text); return; }
            string root = oldRoot;
            txtLog.Clear(); SetBusy(true);
            Thread th = new Thread(delegate()
            {
                try
                {
                    int code = RunPowerShell(Path.Combine(root, @"Tools\HeroicSaveSync\Install-HeroicSaveSync.ps1"), "-Uninstall", true);
                    try
                    {
                        // keep only the language preference on this PC
                        Dictionary<string, object> lc = Util.ReadJson(LocalConfigPath);
                        if (lc != null) { lc.Remove("service"); lc.Remove("serviceName"); lc.Remove("root"); Util.WriteJson(LocalConfigPath, lc); }
                    }
                    catch { }
                    try
                    {
                        string sharedPath = Path.Combine(root, SharedConfigName);
                        Dictionary<string, object> sc = Util.ReadJson(sharedPath);
                        Dictionary<string, object> pcs = sc != null && sc.ContainsKey("pcs") ? sc["pcs"] as Dictionary<string, object> : null;
                        if (pcs != null && pcs.Remove(Environment.MachineName)) Util.WriteJson(sharedPath, sc);
                    }
                    catch { }
                    RestartHeroic(heroicRestart);
                    oldRoot = null;
                    Done(code == 0 ? Tr.T("uninstalled") : Tr.T("uninstallErr", code), code == 0);
                }
                catch (Exception ex) { Log(Tr.T("log.error", ex.Message)); Done(Tr.T("uninstallErr2"), false); }
            });
            th.IsBackground = true; th.Start();
        }
    }

    static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            try { Util.SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            bool newPc = Array.Exists(args, a => string.Equals(a, "/newpc", StringComparison.OrdinalIgnoreCase));
            string lang = null;
            foreach (string a in args) if (a.StartsWith("/lang:", StringComparison.OrdinalIgnoreCase)) lang = a.Substring(6).ToLowerInvariant();
            bool restart;
            do
            {
                Tr.Init(MainForm.LocalConfigPath);
                if (lang == "ko" || lang == "en") { Tr.Lang = lang; lang = null; }   // /lang:xx for this run only (screenshots, tests)
                MainForm f = new MainForm(newPc);
                Application.Run(f);
                restart = f.RestartRequested;
            } while (restart);
        }
    }
}
