import Foundation
import SwiftUI
import WebKit

/**
 * Gamefa on iPhone and iPad (2026-12-17), as the Android app's Gamefa.kt: only gamefa members use the app. The member
 * logs in on gamefa.com inside the app (the site's plugin gft-app-login) and the app keeps their own key; every
 * translation comes from gamefa's server with it, in Persian.
 */
enum Gamefa {
    static let site = "https://gamefa.com"
    static let main = "https://app.diginoy.com"
    static let backup = "https://app.gamefa.com"
    static let telegram = "https://t.me/app_gamefa"
    static let landing = "https://gamefa.net/app/#iphone"
    private static let d = UserDefaults.standard

    static var token: String { d.string(forKey: "gamefa_token") ?? "" }
    static var name: String { d.string(forKey: "gamefa_name") ?? "" }

    /** the simulator's checks (CI): the screens without a member's login */
    static var demo: Bool { d.string(forKey: "vitDemoText") != nil || d.bool(forKey: "vitNoLogin") }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    static func save(token: String, name: String) {
        d.set(token, forKey: "gamefa_token")
        d.set(String(name.prefix(80)), forKey: "gamefa_name")
    }

    static func forget() {
        d.removeObject(forKey: "gamefa_token")
        d.removeObject(forKey: "gamefa_name")
    }

    /** What the core always runs with: gamefa's server, Persian, this member's key. */
    static func settings() -> [String: Any] {
        ["engine": "libre", "libre_url": main, "libre_key": token, "target_lang": "fa", "ui_lang": "fa"]
    }

    static func isToken(_ t: String) -> Bool {
        t.range(of: "^gfa_[0-9a-f]{48}$", options: .regularExpression) != nil
    }

    // ---- requests

    /** POST json; the HTTP status (0: no answer, -1: too late) and the answer's JSON. */
    static func post(_ url: String, _ body: [String: Any], token: String? = nil, timeout: TimeInterval = 15) async -> (Int, [String: Any]) {
        guard let u = URL(string: url), let data = try? JSONSerialization.data(withJSONObject: body) else { return (0, [:]) }
        var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let t = token { r.setValue(t, forHTTPHeaderField: "X-Gfapp-Token") }
        r.httpBody = data
        return await send(r)
    }

    static func get(_ url: String, timeout: TimeInterval = 15) async -> (Int, [String: Any]) {
        guard let u = URL(string: url) else { return (0, [:]) }
        return await send(URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout))
    }

    static func send(_ r: URLRequest) async -> (Int, [String: Any]) {
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, j)
        } catch let e as URLError where e.code == .timedOut {
            return (-1, [:])
        } catch {
            return (0, [:])
        }
    }

    /** gamefa's server under its first address, or the second when that doesn't answer. */
    static func server(_ path: String, _ body: [String: Any]? = nil, timeout: TimeInterval = 15) async -> (Int, [String: Any]) {
        var last: (Int, [String: Any]) = (0, [:])
        for base in [main, backup] {
            last = body == nil ? await get(base + path, timeout: timeout) : await post(base + path, body!, timeout: timeout)
            if last.0 > 0 && last.0 != 502 && last.0 != 504 && last.0 < 520 { return last }
        }
        return last
    }

    static func failText(_ code: Int) -> String {
        code == -1 ? "سرور دیر جواب داد (اینترنت شما وصل است). چند ثانیه بعد دوباره امتحان کنید."
            : "به سرور گیمفا وصل نشد. اینترنت را بررسی کنید؛ اگر VPN روشن است، یک بار خاموشش کنید و دوباره امتحان کنید."
    }

    /** The account ID of a PSN online ID, found by gamefa.com (no sign-in to Sony): its number, or why not. */
    static func psn(_ onlineId: String) async -> (id: String?, name: String, error: String) {
        let (code, j) = await post(site + "/wp-json/gfapp/v1/msg/psn", ["online_id": onlineId], token: token, timeout: 75)
        if code == 200, let n = (j["account_id"] as? String) ?? (j["account_id"] as? NSNumber)?.stringValue, let id = Psn.accountIdOf(n) {
            return (id, j["online_id"] as? String ?? onlineId, "")
        }
        if code == 401 { return (nil, "", "ورود شما دیگر معتبر نیست؛ از «بیشتر» خارج شوید و دوباره وارد شوید.") }
        if let m = j["message"] as? String, !m.isEmpty { return (nil, "", m) }
        if code == -1 { return (nil, "", "جواب سونی دیر آمد (اینترنت شما وصل است). یک دقیقه بعد دوباره «پیدا کردن حساب» را بزنید.") }
        return (nil, "", code == 0 ? failText(0) : "پیدا نشد (کد \(code)).")
    }
}

// ------------------------------------------------------------------------------------- the login

/** Before anything else: who the app is for, and the login with a gamefa account. */
struct LoginView: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @State private var open = false
    @State private var error = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image("Logo").resizable().frame(width: 104, height: 104).clipShape(RoundedRectangle(cornerRadius: 24)).padding(.top, 90)
                Text("گیمفا").font(k.font(k.base + 14, .heavy)).foregroundColor(k.text)
                Text("زیرنویس و دوبلهٔ فارسی بازی‌ها").font(k.font(k.base + 1, .bold)).foregroundColor(k.muted)
                KButton("ورود با حساب گیمفا", primary: true) {
                    error = ""
                    open = true
                }
                .padding(.top, 22)
                .accessibilityIdentifier("login")
                Text("با شمارهٔ موبایل یا نام کاربری وارد شوید؛ حساب ندارید؟ همان‌جا ثبت‌نام کنید. یک بار کافی است.")
                    .font(k.font(k.base - 1)).foregroundColor(k.muted).multilineTextAlignment(.center)
                if !error.isEmpty { Callout(error, k.err) }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
        .background(k.bg.ignoresSafeArea())
        .sheet(isPresented: $open) {
            NavigationStack {
                SiteLogin { r in
                    open = false
                    switch r {
                    case let .success(a): m.loggedIn(token: a.token, name: a.name)
                    case let .failure(e): error = e.localizedDescription
                    }
                }
                .ignoresSafeArea(edges: .bottom)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("بستن") { open = false } } }
            }
        }
    }
}

/**
 * The site's own login page in the app. Logged in, its «ورود و بازگشت به برنامه» form (pressed here by itself) sends
 * the key to http://127.0.0.1:<port>/gfapp-login (the way the Windows app has it): taken here, never loaded.
 */
struct SiteLogin: UIViewRepresentable {
    struct Account { let token: String; let name: String }
    let done: (Result<Account, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    func makeUIView(context: Context) -> WKWebView {
        let conf = WKWebViewConfiguration()
        // (an iPad's web view calls itself a Mac: the site counts this login as the member's mobile, not as the computer)
        conf.applicationNameForUserAgent = "GamefaApp/ios-" + Gamefa.version
        let web = WKWebView(frame: .zero, configuration: conf)
        web.navigationDelegate = context.coordinator
        let c = context.coordinator
        if let u = URL(string: "\(Gamefa.site)/?gfapp_login=1&state=\(c.state)&port=\(Coordinator.port)") { web.load(URLRequest(url: u)) }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        static let port = 38791
        let state: String
        private let done: (Result<Account, Error>) -> Void
        private var finished = false

        init(_ d: @escaping (Result<Account, Error>) -> Void) {
            done = d
            var g = SystemRandomNumberGenerator()
            let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
            state = String((0..<24).map { _ in letters.randomElement(using: &g)! })
        }

        private func finish(_ r: Result<Account, Error>) {
            if finished { return }
            finished = true
            done(r)
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.allow) }
            if url.host == "127.0.0.1" || url.scheme == "intent" {
                decisionHandler(.cancel)
                take(url)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            if let url = webView.url, url.host == "127.0.0.1" {
                webView.stopLoading()
                take(url)
            }
        }

        private func take(_ url: URL) {
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func v(_ n: String) -> String { (q.first { $0.name == n }?.value ?? "").replacingOccurrences(of: "+", with: " ") }
            guard v("state") == state, Gamefa.isToken(v("token")) else {
                finish(.failure(CoreFailure("ورود کامل نشد؛ دوباره امتحان کنید.")))
                return
            }
            finish(.success(Account(token: v("token"), name: v("name"))))
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard webView.url?.absoluteString.contains("gfapp_login=1") == true else { return }
            webView.evaluateJavaScript("(function(){if(window.__gf)return;var a=document.querySelector('a[href^=\"http://127.0.0.1\"]');if(a){window.__gf=1;location.href=a.href;return;}var f=document.querySelector('form[action*=\"gfapp_login\"]');if(f){window.__gf=1;f.submit();}})()", completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let e = error as NSError
            // (a navigation taken above ends as "cancelled" or "interrupted": not a failure)
            if finished || e.code == NSURLErrorCancelled || e.domain == "WebKitErrorDomain" { return }
            finish(.failure(CoreFailure("صفحهٔ ورود باز نشد. اینترنت را بررسی کنید؛ اگر VPN روشن است، یک بار خاموشش کنید و دوباره امتحان کنید.")))
        }
    }
}
