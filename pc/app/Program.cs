// QLEAR 데스크톱 앱 — 창 하나에 시험판 화면(start.html) + 창 없이 도는 읽기 엔진(bank.html?in=pc) + 127.0.0.1:47821 작은 서버
// · Edge·PowerShell·VBS를 쓰지 않음 (AhnLab이 wscript→powershell을 막던 것, 숨은 Edge가 끊기던 것)
// · 창을 닫아도 알림 영역에서 계속 읽음. 파일은 이 PC 밖으로 나가지 않음
// · 서버 주소·동작은 PowerShell 판(pc/lite/qlear-pc.ps1)과 같음: /status /items /pick /rescan /msg /pc/* /pick-share /share-off /restart-engine /update /quit + /show
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace Qlear
{
    static class App
    {
        public const string Ver = "1.0.2";
        public const int Port = 47821;
        public static string Base = "https://wontaekim731.github.io/rainsafter/";
        public static string Origin;
        public static string DataDir, DbDir, ItemsFile, BankFile, MetaFile, CfgFile, LogFile, InstallDir;
        public static bool Hidden;
        public static readonly UTF8Encoding U8 = new UTF8Encoding(false);
        public static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        public static MainForm Win;
        public static Mutex One;

        public static void Log(string m)
        {
            try { lock (U8) File.AppendAllText(LogFile, DateTime.Now.ToString("s") + " " + m + "\r\n", U8); } catch { }
        }

        [STAThread]
        static void Main(string[] args)
        {
            Hidden = args.Any(a => a == "--hidden" || a == "-Hidden");
            var env = Environment.GetEnvironmentVariable("QLEAR_BASE"); if (!string.IsNullOrEmpty(env)) Base = env;
            Origin = new Uri(Base).GetLeftPart(UriPartial.Authority);
            var la = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            DataDir = Environment.GetEnvironmentVariable("QLEAR_DATA"); if (string.IsNullOrEmpty(DataDir)) DataDir = Path.Combine(la, "QLEAR PC");   // 예전 PC 판과 같은 곳: 설정·문제 DB를 그대로 이어 씀
            Directory.CreateDirectory(DataDir);
            DbDir = Path.Combine(DataDir, "db"); Directory.CreateDirectory(DbDir);
            ItemsFile = Path.Combine(DbDir, "items.json"); BankFile = Path.Combine(DbDir, "bank.json"); MetaFile = Path.Combine(DbDir, "meta.json");
            CfgFile = Path.Combine(DataDir, "settings.json"); LogFile = Path.Combine(DataDir, "log.txt");
            InstallDir = Path.GetDirectoryName(Application.ExecutablePath);

            if (args.Contains("--uninstall")) { Setup.Uninstall(); return; }

            bool created; One = new Mutex(true, "Local\\QLEAR-app-one", out created);
            if (!created)
            {
                // 이미 켜져 있으면 그 창을 앞으로 (알림 영역에 숨어 있어도)
                try { using (var wc = new WebClient()) wc.UploadString("http://127.0.0.1:" + Port + "/show", ""); } catch { }
                return;
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            try { File.Delete(Path.Combine(InstallDir, "QLEAR.old.exe")); } catch { }
            Log("start app v" + Ver + (Hidden ? " hidden" : ""));
            State.Load();
            Old.Retire();   // 예전 PowerShell 판·숨은 Edge 엔진이 켜져 있으면 끔
            if (!Server.Start()) { MessageBox.Show("QLEAR를 켜지 못했어요. 컴퓨터를 다시 켠 뒤 한 번 더 열어 주세요.", "QLEAR"); return; }
            try
            {
                var arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "win-arm64" : Environment.Is64BitProcess ? "win-x64" : "win-x86";
                var ld = Path.Combine(InstallDir, "runtimes", arch, "native"); if (Directory.Exists(ld)) CoreWebView2Environment.SetLoaderDllFolderPath(ld);
            }
            catch (Exception e) { Log("loader: " + e.Message); }
            try { CoreWebView2Environment.GetAvailableBrowserVersionString(); }
            catch
            {
                if (MessageBox.Show("이 컴퓨터에 'Microsoft Edge WebView2'가 없어요. 받는 쪽을 열까요? (무료, 1분)", "QLEAR", MessageBoxButtons.YesNo) == DialogResult.Yes)
                    Process.Start("https://go.microsoft.com/fwlink/p/?LinkId=2124703");
                return;
            }
            Win = new MainForm();
            Win.Boot();
            if (!Hidden) Win.Show();
            Application.Run(new ApplicationContext());
            Server.Stop(); Awake.Set(false); Log("quit");
        }
    }

    // ── 설정·상태 (서버 스레드와 화면 스레드가 함께 씀) ──
    static class State
    {
        public static readonly object L = new object();
        public static string Folder = "", Share = ""; public static long Pulled = 0;
        public static string Status = "";
        public static readonly List<string> Cmds = new List<string>();
        public static bool Busy, ResetOk; public static string MoveSig = ""; public static DateTime MoveAt = DateTime.Now;
        public static long MetaAt, MetaSize; public static int MetaN;
        public static DateTime EngSeen = DateTime.MinValue, EngStart = DateTime.Now, EngineAt = DateTime.MinValue;
        public static string Upd = ""; public static DateTime UpdSeen = DateTime.MinValue, UpdAt = DateTime.Now.AddMinutes(-28);
        public static Dictionary<string, object> ShareInfo; public static string ShareErr = ""; public static DateTime ShareAt = DateTime.MinValue;
        public static string PcName = Environment.MachineName;

        public static void Load()
        {
            try
            {
                if (File.Exists(App.CfgFile))
                {
                    var j = App.Json.Deserialize<Dictionary<string, object>>(File.ReadAllText(App.CfgFile, Encoding.UTF8).Trim('﻿'));
                    if (j.TryGetValue("folder", out var f) && f != null) Folder = f.ToString();
                    if (j.TryGetValue("share", out var s) && s != null) Share = s.ToString();
                    if (j.TryGetValue("pulled", out var p) && p != null) long.TryParse(p.ToString(), out Pulled);
                }
            }
            catch (Exception e) { App.Log("cfg: " + e.Message); }
            try
            {
                if (File.Exists(App.MetaFile))
                {
                    var j = App.Json.Deserialize<Dictionary<string, object>>(File.ReadAllText(App.MetaFile, Encoding.UTF8).Trim('﻿'));
                    MetaAt = Convert.ToInt64(j["at"]); MetaN = Convert.ToInt32(j["n"]); MetaSize = Convert.ToInt64(j["size"]);
                }
            }
            catch { }
        }
        public static void SaveCfg()
        {
            try { File.WriteAllText(App.CfgFile, App.Json.Serialize(new Dictionary<string, object> { { "folder", Folder }, { "share", Share }, { "pulled", Pulled } }), App.U8); } catch { }
        }
        public static void Cmd(string json) { lock (L) Cmds.Add(json); }
    }

    // ── 파일 저장 도우미 ──
    static class Fs
    {
        public static FileStream OpenShared(string p) => new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        // 새 파일을 다 쓴 뒤에만 바꿔 끼움 (쓰다가 꺼져도 예전 파일은 남음, 바로 전 것은 .prev)
        public static void SaveAtomic(string path, Action<string> writer)
        {
            var tmp = path + ".tmp"; writer(tmp);
            if (File.Exists(path)) File.Replace(tmp, path, path + ".prev"); else File.Move(tmp, path);
        }
        public static void SaveStream(string path, Stream s) => SaveAtomic(path, f => { using (var o = File.Create(f)) s.CopyTo(o); });
    }

    // ── 학원 공유 폴더 동기화 (OneDrive·NAS 안 'QLEAR 문제 DB') ──
    static class ShareSync
    {
        public static string Dir() => string.IsNullOrEmpty(State.Share) ? null : Path.Combine(State.Share, "QLEAR 문제 DB");
        public static void Push()
        {
            var d = Dir(); if (d == null || !File.Exists(App.BankFile)) return;
            try
            {
                Directory.CreateDirectory(d);
                Fs.SaveAtomic(Path.Combine(d, "bank.json"), f => File.Copy(App.BankFile, f, true));
                var m = new Dictionary<string, object> { { "at", State.MetaAt }, { "n", State.MetaN }, { "size", State.MetaSize }, { "pc", State.PcName } };
                File.WriteAllText(Path.Combine(d, "meta.json"), App.Json.Serialize(m), App.U8);
                State.ShareInfo = m; State.ShareErr = ""; App.Log("share push n=" + State.MetaN);
            }
            catch (Exception e) { State.ShareErr = e.Message; App.Log("share push: " + e.Message); }
        }
        public static void Check()
        {
            State.ShareAt = DateTime.Now; var d = Dir(); if (d == null) return;
            try
            {
                var mf = Path.Combine(d, "meta.json");
                if (!File.Exists(mf)) { State.ShareInfo = null; if (File.Exists(App.BankFile)) Push(); return; }
                var j = App.Json.Deserialize<Dictionary<string, object>>(File.ReadAllText(mf, Encoding.UTF8).Trim('﻿'));
                State.ShareInfo = j; State.ShareErr = "";
                var pc = j.ContainsKey("pc") ? Convert.ToString(j["pc"]) : ""; var at = j.ContainsKey("at") ? Convert.ToInt64(j["at"]) : 0;
                if (pc != State.PcName && at > State.Pulled) { State.Pulled = at; State.SaveCfg(); State.Cmd("{\"type\":\"pc-dbpull\"}"); App.Log("share pull from " + pc); }
            }
            catch (Exception e) { State.ShareErr = e.Message; App.Log("share check: " + e.Message); }
        }
    }

    // ── 읽는 동안 절전 막기 ──
    static class Awake
    {
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
        public static void Set(bool on) { try { SetThreadExecutionState(on ? 0x80000001u : 0x80000000u); } catch { } }
    }

    // ── 예전 PC 판(PowerShell 서버 + 숨은 Edge 엔진) 정리 ──
    static class Old
    {
        public static void Retire()
        {
            try
            {
                // 같은 주소에 예전 PowerShell 판이 떠 있으면 끄라고 부탁
                var req = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + App.Port + "/status"); req.Timeout = 1500;
                string s; using (var r = req.GetResponse()) using (var sr = new StreamReader(r.GetResponseStream())) s = sr.ReadToEnd();
                if (s.Contains("\"lite\":true"))
                {
                    App.Log("old PowerShell server found, quit");
                    using (var wc = new WebClient()) wc.UploadString("http://127.0.0.1:" + App.Port + "/quit", "");
                    Thread.Sleep(1500);
                }
            }
            catch { }
            KillStray();
            // 예전 판 바로가기(작업 표시줄 시작프로그램 포함)는 설치 때 지우지만, 남아 있어도 이 앱을 다시 켜지 않게 시작프로그램 것만 확인
            try { var st = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "QLEAR PC.lnk"); if (File.Exists(st)) File.Delete(st); } catch { }
        }
        public static void KillStray()
        {
            try
            {
                using (var q = new System.Management.ManagementObjectSearcher("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='msedge.exe' OR Name='powershell.exe'"))
                    foreach (System.Management.ManagementObject p in q.Get())
                    {
                        var cl = Convert.ToString(p["CommandLine"]) ?? ""; var id = Convert.ToInt32(p["ProcessId"]);
                        bool edgeEngine = cl.Contains("bank.html?in=pc&pcs=") && !cl.Contains("--type=") && cl.Contains("--headless");
                        bool psServer = cl.Contains("qlear-pc.ps1");
                        if (edgeEngine || psServer) { App.Log("kill old pid=" + id); try { Process.GetProcessById(id).Kill(); } catch { } }
                    }
            }
            catch (Exception e) { App.Log("stray: " + e.Message); }
        }
    }

    // ── 폴더 고르기 (최신 탐색기 모양 IFileOpenDialog 폴더 모드) ──
    static class FolderPicker
    {
        [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")] class FileOpenDialogCls { }
        [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IFileOpenDialog
        {
            [PreserveSig] int Show(IntPtr hwnd);
            void SetFileTypes(uint c, IntPtr f); void SetFileTypeIndex(uint i); void GetFileTypeIndex(out uint i);
            void Advise(IntPtr p, out uint c); void Unadvise(uint c);
            void SetOptions(uint fos); void GetOptions(out uint fos);
            void SetDefaultFolder(IShellItem si); void SetFolder(IShellItem si); void GetFolder(out IShellItem si); void GetCurrentSelection(out IShellItem si);
            void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string n); void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string n);
            void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string t); void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string t); void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string t);
            void GetResult(out IShellItem si); void AddPlace(IShellItem si, int fdap); void SetDefaultExtension([MarshalAs(UnmanagedType.LPWStr)] string e);
            void Close(int hr); void SetClientGuid(ref Guid g); void ClearClientData(); void SetFilter(IntPtr f);
            void GetResults(out IntPtr r); void GetSelectedItems(out IntPtr r);
        }
        [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellItem
        {
            void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, out IntPtr ppv); void GetParent(out IShellItem si);
            void GetDisplayName(uint sigdn, [MarshalAs(UnmanagedType.LPWStr)] out string name); void GetAttributes(uint mask, out uint attrs); void Compare(IShellItem si, uint hint, out int order);
        }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
        static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, out IShellItem item);

        public static string Pick(string initial, string title, string ok, IntPtr owner)
        {
            try
            {
                var d = (IFileOpenDialog)new FileOpenDialogCls();
                try
                {
                    d.SetOptions(0x20 | 0x40 | 0x800);
                    d.SetTitle(title); d.SetOkButtonLabel(ok);
                    if (!string.IsNullOrEmpty(initial) && Directory.Exists(initial)) { try { var g = typeof(IShellItem).GUID; SHCreateItemFromParsingName(initial, IntPtr.Zero, ref g, out var it); d.SetFolder(it); } catch { } }
                    if (d.Show(owner) != 0) return "";
                    d.GetResult(out var r); r.GetDisplayName(0x80058000, out var p); return p ?? "";
                }
                finally { Marshal.ReleaseComObject(d); }
            }
            catch (Exception e)
            {
                App.Log("picker: " + e.Message);
                using (var fb = new FolderBrowserDialog { Description = title, ShowNewFolderButton = false, SelectedPath = initial ?? "" })
                    return fb.ShowDialog() == DialogResult.OK ? fb.SelectedPath : "";
            }
        }
        // 화면 스레드에서 열고 결과를 돌려줌
        public static string PickFolder(bool share)
        {
            string sel = "";
            var t = share ? "문제 DB를 함께 쓸 학원 공유 폴더(OneDrive·NAS)를 골라 주세요" : "문제집 PDF가 든 폴더를 골라 주세요";
            var ok = share ? "이 폴더에 저장" : "이 폴더 읽기";
            var init = share ? State.Share : State.Folder;
            App.Win.Invoke((Action)(() => { App.Win.ShowUp(); sel = Pick(init, t, ok, App.Win.Handle); }));
            if (string.IsNullOrEmpty(sel)) return "";
            if (share) { State.Share = sel; State.Pulled = 0; State.SaveCfg(); App.Log("share=" + sel); ShareSync.Push(); State.ShareAt = DateTime.MinValue; return sel; }
            State.Folder = sel; State.SaveCfg(); State.Cmd("{\"type\":\"pc-rescan\"}"); App.Log("folder=" + sel);
            App.Win.BeginInvoke((Action)App.Win.UpdateTray);
            return sel;
        }
    }

    // ── 127.0.0.1:47821 작은 서버 ──
    static class Server
    {
        static HttpListener L;
        static readonly Regex LocalO = new Regex(@"^http://(localhost|127\.0\.0\.1)(:\d+)?$");
        public static bool Start()
        {
            for (int i = 0; i < 40; i++)
            {
                try { L = new HttpListener(); L.Prefixes.Add("http://127.0.0.1:" + App.Port + "/"); L.Start(); break; }
                catch (Exception e) { if (i == 0) App.Log("port busy, wait: " + e.Message); L = null; Thread.Sleep(500); }
            }
            if (L == null) return false;
            new Thread(Loop) { IsBackground = true, Name = "server" }.Start();
            return true;
        }
        public static void Stop() { try { L?.Stop(); } catch { } }
        static void Loop()
        {
            while (L != null && L.IsListening)
            {
                HttpListenerContext c; try { c = L.GetContext(); } catch { break; }
                ThreadPool.QueueUserWorkItem(_ => { try { Handle(c); } catch (Exception e) { App.Log("handle: " + e.Message); try { c.Response.Abort(); } catch { } } });
            }
        }
        static bool OkOrigin(string o) => o == App.Origin || LocalO.IsMatch(o);
        static void Send(HttpListenerContext c, int code, string type, object body)
        {
            var res = c.Response; res.StatusCode = code; var o = c.Request.Headers["Origin"];
            res.AddHeader("Access-Control-Allow-Origin", !string.IsNullOrEmpty(o) && OkOrigin(o) ? o : App.Origin);
            res.AddHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS"); res.AddHeader("Access-Control-Allow-Headers", "Content-Type");
            res.AddHeader("Access-Control-Allow-Private-Network", "true"); res.AddHeader("Vary", "Origin"); res.AddHeader("Cache-Control", "no-store");
            if (type != null) res.ContentType = type;
            try
            {
                if (body is string s) { var b = Encoding.UTF8.GetBytes(s); res.ContentLength64 = b.Length; res.OutputStream.Write(b, 0, b.Length); }
                else if (body is Stream st) { using (st) { res.ContentLength64 = st.Length; st.CopyTo(res.OutputStream); } }
            }
            catch { }
            finally { try { res.OutputStream.Close(); } catch { } }
        }
        static string Body(HttpListenerRequest r) { using (var sr = new StreamReader(r.InputStream, Encoding.UTF8)) return sr.ReadToEnd(); }
        static string J(string s) => App.Json.Serialize(s ?? "");
        static string PcInfo()
        {
            int e = -1; if (State.EngSeen != DateTime.MinValue) e = (int)(DateTime.Now - State.EngSeen).TotalSeconds; else if ((DateTime.Now - State.EngStart).TotalSeconds < 60) e = 0;
            var sb = new StringBuilder("{\"version\":" + J(App.Ver) + ",\"app\":true,\"picker\":\"new\",\"share\":" + J(State.Share) + ",\"pcname\":" + J(State.PcName));
            var si = State.ShareInfo; if (si != null) sb.Append(",\"sh\":{\"at\":" + Convert.ToInt64(si.ContainsKey("at") ? si["at"] : 0) + ",\"n\":" + Convert.ToInt32(si.ContainsKey("n") ? si["n"] : 0) + ",\"pc\":" + J(Convert.ToString(si.ContainsKey("pc") ? si["pc"] : "")) + "}");
            if (!string.IsNullOrEmpty(State.ShareErr)) sb.Append(",\"shErr\":" + J(State.ShareErr));
            sb.Append(",\"db\":{\"at\":" + State.MetaAt + ",\"n\":" + State.MetaN + ",\"size\":" + State.MetaSize + "}");
            if (!string.IsNullOrEmpty(State.Upd)) sb.Append(",\"upd\":" + J(State.Upd));
            sb.Append(",\"eng\":" + e + ",\"folder\":" + J(State.Folder) + ",\"ready\":" + (string.IsNullOrEmpty(State.Status) ? "false" : "true") + "}");
            return sb.ToString();
        }
        static string FileList()
        {
            if (string.IsNullOrEmpty(State.Folder) || !Directory.Exists(State.Folder)) return "[]";
            var root = Path.GetFullPath(State.Folder).TrimEnd('\\', '/'); var top = Path.GetFileName(root); if (string.IsNullOrEmpty(top)) top = root.Replace(":", "");
            var list = new List<Dictionary<string, object>>();
            var st = new Stack<string>(); st.Push(root);
            while (st.Count > 0 && list.Count < 2000)
            {
                var d = st.Pop();
                try { foreach (var s in Directory.GetDirectories(d)) st.Push(s); } catch { }
                try
                {
                    foreach (var f in Directory.GetFiles(d, "*.pdf"))
                    {
                        if (list.Count >= 2000) break;
                        var fi = new FileInfo(f); var rel = f.Substring(root.Length).TrimStart('\\', '/').Replace('\\', '/');
                        list.Add(new Dictionary<string, object> { { "path", top + "/" + rel }, { "rel", rel }, { "size", fi.Length }, { "mtime", (long)(fi.LastWriteTimeUtc - new DateTime(1970, 1, 1)).TotalMilliseconds } });
                    }
                }
                catch { }
            }
            return App.Json.Serialize(list);
        }
        // HttpListener QueryString decodes %XX with the system code page (CP949 on Korean Windows) -> Korean names break. Decode UTF-8 ourselves.
        static string Qp(HttpListenerRequest r, string name)
        {
            var raw = r.RawUrl ?? ""; int i = raw.IndexOf('?'); if (i < 0) return "";
            foreach (var kv in raw.Substring(i + 1).Split('&'))
            {
                int e = kv.IndexOf('='); var k = e < 0 ? kv : kv.Substring(0, e);
                if (k != name) continue;
                var v = e < 0 ? "" : kv.Substring(e + 1).Replace('+', ' ');
                try { return Uri.UnescapeDataString(v); } catch { return v; }
            }
            return "";
        }
        static Stream OpenPdf(string rel)
        {
            if (string.IsNullOrEmpty(State.Folder) || string.IsNullOrEmpty(rel)) return null;
            var root = Path.GetFullPath(State.Folder).TrimEnd('\\', '/');
            var top = Path.GetFileName(root);
            foreach (var cand in new[] { rel, rel.Normalize(NormalizationForm.FormC), rel.Normalize(NormalizationForm.FormD) })
            {
                var r2 = cand.Replace('\\', '/');
                for (int pass = 0; pass < 2; pass++)
                {
                    if (pass == 1) { if (!string.IsNullOrEmpty(top) && r2.StartsWith(top + "/")) r2 = r2.Substring(top.Length + 1); else break; }
                    var full = Path.GetFullPath(Path.Combine(root, r2.Replace('/', Path.DirectorySeparatorChar)));
                    if (!full.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) || !full.ToLowerInvariant().EndsWith(".pdf")) continue;
                    if (File.Exists(full)) return Fs.OpenShared(full);
                }
            }
            return null;
        }
        static void Handle(HttpListenerContext c)
        {
            var req = c.Request; var p = req.Url.AbsolutePath; var m = req.HttpMethod; var o = req.Headers["Origin"];
            const string JT = "application/json; charset=utf-8";
            if (!string.IsNullOrEmpty(o) && !OkOrigin(o)) { Send(c, 403, JT, "{\"error\":\"origin\"}"); return; }
            if (m == "OPTIONS") { Send(c, 204, null, ""); return; }
            bool post = m == "POST";
            switch (p)
            {
                case "/status":
                    {
                        var s = State.Status?.TrimEnd();
                        Send(c, 200, JT, !string.IsNullOrEmpty(s) && s.EndsWith("}") ? s.Substring(0, s.Length - 1) + ",\"pc\":" + PcInfo() + "}" : "{\"pc\":" + PcInfo() + "}"); return;
                    }
                case "/items":
                    if (File.Exists(App.ItemsFile)) { try { Send(c, 200, JT, Fs.OpenShared(App.ItemsFile)); return; } catch { } }
                    Send(c, 200, JT, "[]"); return;
                case "/show": if (post) { App.Win?.BeginInvoke((Action)App.Win.ShowUp); Send(c, 200, JT, "{\"ok\":true}"); return; } break;
                case "/pick": if (post) { var f = FolderPicker.PickFolder(false); Send(c, 200, JT, "{\"folder\":" + J(f) + "}"); return; } break;
                case "/pick-share": if (post) { var f = FolderPicker.PickFolder(true); Send(c, 200, JT, "{\"share\":" + J(f) + "}"); return; } break;
                case "/share-off": if (post) { State.Share = ""; State.SaveCfg(); State.ShareInfo = null; Send(c, 200, JT, "{\"ok\":true}"); return; } break;
                case "/rescan": if (post) { State.Cmd("{\"type\":\"pc-rescan\"}"); Send(c, 200, JT, "{\"ok\":true}"); return; } break;
                case "/msg":
                    if (post)
                    {
                        Dictionary<string, object> x = null; try { x = App.Json.Deserialize<Dictionary<string, object>>(Body(req)); } catch { }
                        var type = x != null && x.ContainsKey("type") ? Convert.ToString(x["type"]) : "";
                        if (!Regex.IsMatch(type, "^qlbank-(reset|delbook|reread|retry)$")) { Send(c, 400, JT, "{\"error\":\"type\"}"); return; }
                        if (type == "qlbank-reset") { State.Folder = ""; State.SaveCfg(); State.ResetOk = true; try { Fs.SaveAtomic(App.ItemsFile, f => File.WriteAllText(f, "[]", App.U8)); } catch { } }
                        var cmd = "{\"type\":" + J(type); if (x.ContainsKey("name") && x["name"] != null) cmd += ",\"name\":" + J(Convert.ToString(x["name"])); State.Cmd(cmd + "}");
                        Send(c, 200, JT, "{\"ok\":true}"); return;
                    }
                    break;
                case "/pc/files": Send(c, 200, JT, FileList()); return;
                case "/pc/file":
                    {
                        var q = Qp(req, "p"); Stream fs = null; string why = "";
                        try { fs = OpenPdf(q); if (fs == null) why = "not found"; } catch (Exception e) { why = e.Message; }
                        if (fs == null) App.Log("pc/file fail: " + q + " : " + why);
                        if (fs != null) Send(c, 200, "application/pdf", fs); else Send(c, 404, JT, "{\"error\":\"file\"}"); return;
                    }
                case "/pc/status":
                    if (post)
                    {
                        State.EngSeen = DateTime.Now; var s = Body(req); State.Status = s;
                        try
                        {
                            var x = App.Json.Deserialize<Dictionary<string, object>>(s);
                            bool T(string k) => x.ContainsKey(k) && x[k] != null && !(x[k] is bool b && !b) && Convert.ToString(x[k]) != "0" && Convert.ToString(x[k]) != "";
                            string V(string k) => x.ContainsKey(k) ? Convert.ToString(x[k]) : "0";
                            State.Busy = T("busy") || T("cls");
                            // 1.0.1: 진행(쪽·문항·유형·정답)이 움직였는지 기억 → 5분 넘게 그대로면 엔진을 새로 엶 (스캔 글자 인식이 멈춰 같은 쪽에 붙어 있던 것)
                            var txt = Regex.Replace(Regex.Replace(V("txt"), @" · \d+초.*$", ""), @" · \d+곳에서 동시에.*$", "");
                            var sig = string.Join("|", V("cur"), txt, V("pct"), V("items"), V("eng"), V("keys"), V("hqd"), State.Busy ? "1" : "0");
                            if (sig != State.MoveSig) { State.MoveSig = sig; State.MoveAt = DateTime.Now; }
                            App.Win?.SetTray(State.Busy ? "읽는 중 · 문제 " + V("items") + " · 유형 " + V("eng") : "다 읽음 · 문제 " + V("items") + " · 정답 " + V("keys"));
                        }
                        catch { }
                    }
                    Send(c, 200, JT, "{\"ok\":true}"); return;
                case "/pc/items":
                    if (post)
                    {
                        // 엔진이 막 켜져 보내는 빈 목록으로 저장된 문제를 덮지 않음 (모두 지우기 뒤에만 비움)
                        long old = File.Exists(App.ItemsFile) ? new FileInfo(App.ItemsFile).Length : 0;
                        if (req.ContentLength64 > 4 || State.ResetOk || old <= 4) { try { Fs.SaveStream(App.ItemsFile, req.InputStream); } catch (Exception e) { App.Log("items save: " + e.Message); } }
                        else { try { req.InputStream.CopyTo(Stream.Null); } catch { } }
                    }
                    Send(c, 200, JT, "{\"ok\":true}"); return;
                case "/pc/db":
                    if (post)
                    {
                        int n = 0; int.TryParse(Qp(req, "n"), out n);
                        if (n == 0 && !State.ResetOk && State.MetaN > 0) { Send(c, 200, JT, "{\"ok\":false,\"why\":\"empty\"}"); return; }
                        try
                        {
                            Fs.SaveStream(App.BankFile, req.InputStream);
                            State.MetaAt = DateTimeOffset.Now.ToUnixTimeMilliseconds(); State.MetaN = n; State.MetaSize = new FileInfo(App.BankFile).Length;
                            File.WriteAllText(App.MetaFile, "{\"at\":" + State.MetaAt + ",\"n\":" + n + ",\"size\":" + State.MetaSize + "}", App.U8);
                            App.Log("db saved n=" + n + " size=" + State.MetaSize); ShareSync.Push();
                            Send(c, 200, JT, "{\"ok\":true}");
                        }
                        catch (Exception e) { App.Log("db save: " + e.Message); Send(c, 500, JT, "{\"ok\":false}"); }
                        return;
                    }
                    else
                    {
                        string src = App.BankFile;
                        if (Qp(req, "src") == "share") { var sd = ShareSync.Dir(); src = sd == null ? "" : Path.Combine(sd, "bank.json"); }
                        if (src != "" && File.Exists(src)) Send(c, 200, JT, Fs.OpenShared(src)); else Send(c, 404, JT, "{\"error\":\"none\"}");
                        return;
                    }
                case "/pc/cmd":
                    {
                        State.EngSeen = DateTime.Now; string a; lock (State.L) { a = "[" + string.Join(",", State.Cmds) + "]"; State.Cmds.Clear(); }
                        Send(c, 200, JT, a); return;
                    }
                case "/restart-engine": if (post) { Send(c, 200, JT, "{\"ok\":true}"); App.Log("restart engine (asked)"); App.Win?.BeginInvoke((Action)(() => App.Win.RestartEngine(true))); return; } break;
                case "/update": if (post) { Send(c, 200, JT, "{\"ok\":true}"); Task.Run(() => Updater.Check(true)); return; } break;
                case "/quit": if (post) { Send(c, 200, JT, "{\"ok\":true}"); App.Win?.BeginInvoke((Action)App.Win.QuitApp); return; } break;
            }
            Send(c, 404, JT, "{\"error\":\"not found\"}");
        }
    }

    // ── 스스로 업데이트: 30분마다 pc/app/version.txt, 새것이면 QLEAR.exe를 받아 검사 → 바꿔 끼우고 다시 켬 ──
    static class Updater
    {
        static int running;
        public static void Check(bool force)
        {
            if (Interlocked.Exchange(ref running, 1) == 1) return;
            try
            {
                if (Environment.GetEnvironmentVariable("QLEAR_BASE") != null && Environment.GetEnvironmentVariable("QLEAR_UPD") == null) return;
                State.UpdAt = DateTime.Now;
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;
                using (var wc = new WebClient())
                {
                    var t = DateTimeOffset.Now.ToUnixTimeSeconds();
                    var nv = wc.DownloadString(App.Base + "pc/app/version.txt?t=" + t).Trim();
                    if (!Regex.IsMatch(nv, @"^\d+\.\d+\.\d+$") || new Version(nv) <= new Version(App.Ver)) { State.Upd = ""; return; }
                    State.Upd = nv; if (State.UpdSeen == DateTime.MinValue) State.UpdSeen = DateTime.Now;
                    if (!force && State.Busy && (DateTime.Now - State.UpdSeen).TotalMinutes < 30) return;
                    var tmp = Path.Combine(App.DataDir, "update"); Directory.CreateDirectory(tmp);
                    var ne = Path.Combine(tmp, "QLEAR.exe");
                    wc.DownloadFile(App.Base + "pc/app/QLEAR.exe?t=" + t, ne);
                    var fv = FileVersionInfo.GetVersionInfo(ne);
                    if (fv.ProductVersion == null || !fv.ProductVersion.StartsWith(nv)) { App.Log("update bad file " + fv.ProductVersion); return; }
                    var cur = Application.ExecutablePath; var old = Path.Combine(App.InstallDir, "QLEAR.old.exe");
                    try { File.Delete(old); } catch { }
                    File.Move(cur, old); File.Copy(ne, cur, true);
                    try { Microsoft.Win32.Registry.SetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEAR", "DisplayVersion", nv); } catch { }
                    App.Log("update " + App.Ver + " -> " + nv + " (restart)");
                    App.Win.Invoke((Action)(() =>
                    {
                        App.Win.SetTray("새 버전 " + nv + "으로 다시 켜는 중");
                        bool vis = App.Win.Visible;
                        Server.Stop(); try { App.One.ReleaseMutex(); } catch { }
                        Process.Start(new ProcessStartInfo(cur, vis ? "" : "--hidden") { UseShellExecute = false, WorkingDirectory = App.InstallDir });
                        App.Win.QuitApp();
                    }));
                }
            }
            catch (Exception e) { App.Log("update: " + e.Message); }
            finally { Interlocked.Exchange(ref running, 0); }
        }
    }

    // ── 설치 정보 지우기 (앱 목록의 '제거') ──
    static class Setup
    {
        public static void Uninstall()
        {
            if (MessageBox.Show("QLEAR를 이 컴퓨터에서 지울까요?\n(모은 문제 DB는 지우지 않고 남겨 둬요)", "QLEAR", MessageBoxButtons.YesNo) != DialogResult.Yes) return;
            try { using (var wc = new WebClient()) wc.UploadString("http://127.0.0.1:" + App.Port + "/quit", ""); Thread.Sleep(1500); } catch { }
            foreach (var f in new[] { Environment.SpecialFolder.Programs, Environment.SpecialFolder.DesktopDirectory, Environment.SpecialFolder.Startup })
                try { File.Delete(Path.Combine(Environment.GetFolderPath(f), "QLEAR.lnk")); } catch { }
            try { Microsoft.Win32.Registry.CurrentUser.DeleteSubKeyTree(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEAR", false); } catch { }
            // 실행 중인 exe는 바로 못 지우므로, 잠시 뒤 cmd가 폴더를 지움
            Process.Start(new ProcessStartInfo("cmd.exe", "/c ping -n 3 127.0.0.1 >nul & rmdir /s /q \"" + App.InstallDir + "\"") { CreateNoWindow = true, UseShellExecute = false });
            MessageBox.Show("지웠어요.", "QLEAR");
        }
    }

    // ── 창 ──
    class MainForm : Form
    {
        WebView2 ui, eng; Form engHost; NotifyIcon tray; ToolStripMenuItem miState, miFolder;
        System.Windows.Forms.Timer tick; bool quitting; int ticks;
        static readonly string Args = "--disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows --disable-features=LocalNetworkAccessChecks,PrivateNetworkAccessSendPreflights,PrivateNetworkAccessRespectPreflightResults,CalculateNativeWinOcclusion";

        public MainForm()
        {
            Text = "QLEAR"; Width = 1360; Height = 900; StartPosition = FormStartPosition.CenterScreen; MinimumSize = new Size(800, 560);
            try { using (var s = typeof(MainForm).Assembly.GetManifestResourceStream("icon.ico")) Icon = new Icon(s); } catch { }
            ui = new WebView2 { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.FromArgb(246, 247, 249) };
            Controls.Add(ui);

            tray = new NotifyIcon { Icon = Icon, Text = "QLEAR", Visible = true };
            var menu = new ContextMenuStrip();
            miState = new ToolStripMenuItem("읽기 엔진 여는 중…") { Enabled = false }; menu.Items.Add(miState);
            miFolder = new ToolStripMenuItem("") { Enabled = false }; menu.Items.Add(miFolder);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("QLEAR 열기", null, (s, e) => ShowUp());
            menu.Items.Add("문제집 폴더 고르기…", null, (s, e) => Task.Run(() => FolderPicker.PickFolder(false)));
            menu.Items.Add("폴더 다시 읽기", null, (s, e) => State.Cmd("{\"type\":\"pc-rescan\"}"));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("끝내기 (읽기도 멈춤)", null, (s, e) => QuitApp());
            tray.ContextMenuStrip = menu; tray.DoubleClick += (s, e) => ShowUp();
            UpdateTray();

            // 창 없이 도는 읽기 엔진: 화면 밖(보이지 않는 곳)에 둔 창. 최소화·숨김이면 브라우저가 느려지므로 '보이는 창'으로 둠
            engHost = new Form { ShowInTaskbar = false, FormBorderStyle = FormBorderStyle.None, StartPosition = FormStartPosition.Manual, Location = new Point(-32000, -32000), Size = new Size(1280, 900), Text = "QLEAR 엔진" };
            eng = new WebView2 { Dock = DockStyle.Fill }; engHost.Controls.Add(eng);

            tick = new System.Windows.Forms.Timer { Interval = 5000 }; tick.Tick += OnTick;
        }
        // 창을 보이지 않은 채로도(시작프로그램 --hidden) 화면·엔진을 켬
        public async void Boot()
        {
            var _ = Handle;
            await InitUi(); await InitEngine(); tick.Start();
        }

        async Task InitUi()
        {
            try
            {
                var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(App.DataDir, "app-ui"), new CoreWebView2EnvironmentOptions(Args));
                await ui.EnsureCoreWebView2Async(env);
                var w = ui.CoreWebView2;
                w.Settings.IsStatusBarEnabled = false; w.Settings.AreDevToolsEnabled = true;
                w.PermissionRequested += (s, e) => { e.State = CoreWebView2PermissionState.Allow; };
                w.NewWindowRequested += (s, e) => { e.Handled = true; OpenOutside(e.Uri); };
                w.DocumentTitleChanged += (s, e) => { var t = w.DocumentTitle; Text = string.IsNullOrEmpty(t) || t.Contains("github") ? "QLEAR" : t; };
                await w.AddScriptToExecuteOnDocumentCreatedAsync("try{localStorage.setItem('qlear.pc','1');localStorage.setItem('qlear.app','" + App.Ver + "')}catch(e){}");
                w.Navigate(App.Base + "start.html?app=1");
            }
            catch (Exception e) { App.Log("ui: " + e); }
        }
        void OpenOutside(string uri) { try { if (uri.StartsWith("http")) Process.Start(uri); } catch { } }

        CoreWebView2Environment engEnv;
        async Task InitEngine()
        {
            try
            {
                engHost.Show(); engHost.Location = new Point(-32000, -32000);
                engEnv = await CoreWebView2Environment.CreateAsync(null, Path.Combine(App.DataDir, "app-engine"), new CoreWebView2EnvironmentOptions(Args));
                await eng.EnsureCoreWebView2Async(engEnv);
                var w = eng.CoreWebView2;
                w.PermissionRequested += (s, e) => { e.State = CoreWebView2PermissionState.Allow; };
                w.NewWindowRequested += (s, e) => e.Handled = true;
                w.ProcessFailed += (s, e) => { App.Log("engine process failed " + e.ProcessFailedKind); BeginInvoke((Action)(() => RestartEngine(false))); };
                await ClearEngineCache();
                NavEngine();
            }
            catch (Exception e) { App.Log("engine: " + e); SetTray("읽기 엔진을 켜지 못했어요"); }
        }
        async Task ClearEngineCache()
        {
            // 예전 페이지가 남긴 서비스 워커·캐시가 옛 엔진 코드를 내주지 않게 (문제가 든 IndexedDB는 그대로)
            try { await eng.CoreWebView2.Profile.ClearBrowsingDataAsync(CoreWebView2BrowsingDataKinds.ServiceWorkers | CoreWebView2BrowsingDataKinds.CacheStorage | CoreWebView2BrowsingDataKinds.DiskCache); } catch (Exception e) { App.Log("clear: " + e.Message); }
        }
        void NavEngine()
        {
            State.EngineAt = DateTime.Now; State.EngSeen = DateTime.MinValue;
            eng.CoreWebView2?.Navigate(App.Base + "bank.html?in=pc&pcs=" + App.Port + "&t=" + DateTimeOffset.Now.ToUnixTimeSeconds());
            App.Log("engine open");
        }
        public async void RestartEngine(bool asked)
        {
            if (eng.CoreWebView2 == null) { await InitEngine(); return; }
            if (!asked && (DateTime.Now - State.EngineAt).TotalSeconds < 20) return;
            await ClearEngineCache(); NavEngine();
        }

        void OnTick(object s, EventArgs e)
        {
            ticks++;
            // 엔진이 90초 넘게 소식이 없거나, 켠 뒤 2분 동안 한 번도 없으면 다시 엶
            if (eng.CoreWebView2 != null)
            {
                if (State.EngSeen != DateTime.MinValue && (DateTime.Now - State.EngSeen).TotalSeconds > 90) { App.Log("engine silent, reopen"); RestartEngine(false); }
                else if (State.EngSeen == DateTime.MinValue && (DateTime.Now - State.EngineAt).TotalSeconds > 120) { App.Log("engine never reported, reopen"); RestartEngine(false); }
            }
            if (State.Busy && eng.CoreWebView2 != null && (DateTime.Now - State.MoveAt).TotalMinutes > 5 && (DateTime.Now - State.EngineAt).TotalMinutes > 5)
            { App.Log("engine stuck 5 min (" + State.MoveSig + "), reopen"); State.MoveAt = DateTime.Now; RestartEngine(true); }
            if (engHost.Location.X > -30000) engHost.Location = new Point(-32000, -32000);
            Awake.Set(State.Busy);
            if (!string.IsNullOrEmpty(State.Share) && (DateTime.Now - State.ShareAt).TotalSeconds >= 120) Task.Run(() => ShareSync.Check());
            if ((DateTime.Now - State.UpdAt).TotalMinutes >= 30) Task.Run(() => Updater.Check(false));
        }

        public void SetTray(string t)
        {
            if (InvokeRequired) { BeginInvoke((Action)(() => SetTray(t))); return; }
            miState.Text = t; var s = "QLEAR · " + t; tray.Text = s.Length > 63 ? s.Substring(0, 63) : s;
        }
        public void UpdateTray() { miFolder.Text = "폴더: " + (string.IsNullOrEmpty(State.Folder) ? "없음" : State.Folder); }
        public void ShowUp()
        {
            App.Hidden = false;
            if (!Visible) Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate(); BringToFront();
        }
        bool tipShown;
        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            // 창을 닫아도 알림 영역에서 계속 읽음. Windows를 끌 때·끝내기는 진짜로 닫음
            if (!quitting && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true; Hide();
                if (!tipShown) { tipShown = true; try { tray.ShowBalloonTip(4000, "QLEAR는 계속 읽고 있어요", "화면 오른쪽 아래 Q 아이콘을 두 번 누르면 다시 열려요. 끝내려면 아이콘 → 끝내기.", ToolTipIcon.Info); } catch { } }
                return;
            }
            tray.Visible = false; base.OnFormClosing(e);
        }
        public void QuitApp() { quitting = true; try { tray.Visible = false; } catch { } try { engHost.Close(); } catch { } Close(); Application.Exit(); }
    }
}
