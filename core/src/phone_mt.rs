//! Gamefa, F271 (owner 2026-12-27: "the phone's own translation, on the iPhone too"; F246 on Android): a line that is in no pack
//! on the phone and that gamefa's server cannot give now (no internet, the server down or slow, the day's cap full) is translated
//! by the phone itself. It is shown and kept nowhere (`Translator::rough`); the next time gamefa's own translation comes. On
//! Android this stands before the core (run/Offline.kt), here in it, as the iPhone's core asks the server itself.
use anyhow::{Result, bail};
use std::collections::HashMap;
use std::sync::{Arc, Mutex, RwLock, mpsc};
use std::time::{Duration, Instant};

/// Any game that is not gamefa's own: the phone alone translates it, nothing of it goes to the server.
pub const OTHER: &str = "other";
/// how long the server is waited for before the phone's own words are shown (its lines take 0.9 s, one in ten 1.4)
const PATIENCE: Duration = Duration::from_millis(2500);
/// once it did not answer: for so long the phone translates at once, and the server is asked beside it
const DOWN: Duration = Duration::from_secs(20);

/// The app's own small translator (Google's ML Kit). Called from the engine's translating thread; blocking.
pub trait PhoneMt: Send + Sync {
    /// may it translate a line now: switched on, its model here, the player's hours or subscription running?
    fn ready(&self) -> bool;
    /// is this line's Persian of a moment ago up already? (then nothing is waited for)
    fn up(&self, en: &str, game: &str) -> bool;
    /// `en` in Persian, or None when it has nothing fit to show; `why` it was asked, for the support report
    fn line(&self, en: &str, game: &str, why: &str) -> Option<String>;
}

static PHONE: RwLock<Option<Arc<dyn PhoneMt>>> = RwLock::new(None);

/// The app's small translator (set once, at start).
pub fn set(p: Arc<dyn PhoneMt>) {
    *PHONE.write().unwrap_or_else(|e| e.into_inner()) = Some(p);
}

pub fn get() -> Option<Arc<dyn PhoneMt>> {
    PHONE.read().unwrap_or_else(|e| e.into_inner()).clone()
}

/// The server's answer: a translation for each line, and why some came back in English (a cap full), "" otherwise.
#[derive(Clone, Debug, Default)]
pub struct Answer {
    pub out: Vec<String>,
    pub reason: String,
    pub rough: bool,
}

/// Why there is none: the HTTP status, 0 when nothing answered.
#[derive(Debug)]
pub struct Refused {
    pub code: u16,
    pub error: anyhow::Error,
}

/// What the server answered after the phone's words were up already, for the next time the line is read.
#[derive(Default)]
struct State {
    late: HashMap<String, String>,
    down_until: Option<Instant>,
}

/// The server's side of it, as this phone has seen it.
#[derive(Clone, Default)]
pub struct Server(Arc<Mutex<State>>);

fn key(game: &str, en: &str) -> String {
    format!("{game}|{}", en.trim())
}

impl Server {
    fn with<R>(&self, f: impl FnOnce(&mut State) -> R) -> R {
        f(&mut self.0.lock().unwrap_or_else(|e| e.into_inner()))
    }

    fn patience(&self, now: Instant) -> Duration {
        if self.with(|s| s.down_until.is_some_and(|t| now < t)) { Duration::ZERO } else { PATIENCE }
    }

    fn failed(&self, now: Instant) {
        self.with(|s| s.down_until = Some(now + DOWN));
    }

    /// An answer heard to its end, waited for or not: how the server is, and its lines for the next time.
    fn heard(&self, game: &str, texts: &[String], got: &Result<Answer, Refused>, took: Duration) {
        let bad = match got {
            Ok(_) => false,
            Err(r) => r.code == 0 || r.code >= 500,
        };
        self.with(|s| {
            s.down_until = if bad || took > PATIENCE { Some(Instant::now() + DOWN) } else { None };
            if let Ok(a) = got {
                if s.late.len() > 400 {
                    s.late.clear();
                }
                for (en, fa) in texts.iter().zip(&a.out) {
                    if en != fa && !a.rough {
                        s.late.insert(key(game, en), fa.clone());
                    }
                }
            }
        });
    }
}

/// Is `t` one of the coloured words of `line`, asked beside it (`Translator::recolor`)?
fn part(line: &str, t: &str) -> bool {
    line.to_lowercase().contains(t.strip_prefix("the ").unwrap_or(t).trim_end_matches('.').to_lowercase().as_str())
}

/// `texts` from the server (`ask`, on a thread of its own) if it answers in time, and what it did not give from the phone itself:
/// the translations, and whether the phone had a hand in them ("rough": shown, never kept). `doc`: a page to read, not a line that
/// is said.
pub fn translate<F>(server: &Server, phone: &dyn PhoneMt, game: &str, texts: &[String], doc: bool, ask: F) -> Result<(Vec<String>, bool)>
where
    F: FnOnce(Vec<String>) -> Result<Answer, Refused> + Send + 'static,
{
    let mut out: Vec<Option<String>> = server.with(|s| texts.iter().map(|t| if t.trim().is_empty() { Some(t.clone()) } else { s.late.get(&key(game, t)).cloned() }).collect());
    let mut miss: Vec<usize> = (0..texts.len()).filter(|&i| out[i].is_none()).collect();
    if miss.is_empty() {
        return Ok((out.into_iter().flatten().collect(), false));
    }
    let mut why = String::from("other game");
    if game == OTHER {
        if !phone.ready() {
            bail!("the phone's own translator is not ready");
        }
    } else {
        let wait = if phone.up(&texts[miss[0]], game) { Duration::ZERO } else { server.patience(Instant::now()) };
        let (tx, rx) = mpsc::channel();
        let (sv, g, asked) = (server.clone(), game.to_string(), miss.iter().map(|&i| texts[i].clone()).collect::<Vec<_>>());
        std::thread::spawn(move || {
            let t0 = Instant::now();
            let got = ask(asked.clone());
            sv.heard(&g, &asked, &got, t0.elapsed());
            let _ = tx.send(got);
        });
        match rx.recv_timeout(wait) {
            Ok(Ok(a)) => {
                for (&i, fa) in miss.iter().zip(&a.out) {
                    out[i] = Some(fa.clone());
                }
                // (a day's cap: its lines come back in English beside the server's word for it; without one, they are not Persian's
                // to have)
                miss.retain(|&i| !a.reason.is_empty() && out[i].as_ref() == Some(&texts[i]));
                why = a.reason;
            }
            // (429, 408: the server has no time for it now: the phone does it)
            Ok(Err(r)) if (400..500).contains(&r.code) && r.code != 429 && r.code != 408 => return Err(r.error),
            Ok(Err(r)) => why = if r.code == 0 { "no answer".into() } else { format!("HTTP {}", r.code) },
            Err(_) => {
                if !wait.is_zero() {
                    server.failed(Instant::now());
                }
                why = "server slow".into();
            }
        }
    }
    let rough = !miss.is_empty();
    let end = Instant::now() + if doc { Duration::from_secs(15) } else { Duration::from_secs(6) };
    for i in miss {
        // (the coloured words of a line are asked beside it: only the line itself here)
        let beside = i > 0 && !doc && part(&texts[0], &texts[i]);
        if !beside && Instant::now() < end && phone.ready() {
            if let Some(fa) = phone.line(&texts[i], game, &why) {
                out[i] = Some(fa);
            }
        }
    }
    Ok((out.into_iter().zip(texts).map(|(o, t)| o.unwrap_or_else(|| t.clone())).collect(), rough))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering::Relaxed};

    struct Fake {
        ready: AtomicBool,
        up: AtomicBool,
        lines: AtomicUsize,
    }
    impl Fake {
        fn new() -> Self {
            Fake { ready: AtomicBool::new(true), up: AtomicBool::new(false), lines: AtomicUsize::new(0) }
        }
    }
    impl PhoneMt for Fake {
        fn ready(&self) -> bool {
            self.ready.load(Relaxed)
        }
        fn up(&self, _: &str, _: &str) -> bool {
            self.up.load(Relaxed)
        }
        fn line(&self, en: &str, _: &str, _: &str) -> Option<String> {
            self.lines.fetch_add(1, Relaxed);
            (en != "???").then(|| format!("گوشی {}", en.len()))
        }
    }
    fn good(ms: u64) -> impl FnOnce(Vec<String>) -> Result<Answer, Refused> + Send + 'static {
        move |t| {
            std::thread::sleep(Duration::from_millis(ms));
            Ok(Answer { out: t.iter().map(|_| "سرور".to_string()).collect(), ..Answer::default() })
        }
    }
    fn bad(code: u16) -> impl FnOnce(Vec<String>) -> Result<Answer, Refused> + Send + 'static {
        move |_| Err(Refused { code, error: anyhow::anyhow!("HTTP {code}") })
    }
    fn v(t: &[&str]) -> Vec<String> {
        t.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn f271_the_server_first_and_the_phone_when_it_cannot() {
        let (s, p, line) = (Server::default(), Fake::new(), v(&["Open the van."]));
        // the server answers: its own words, kept as ever
        assert_eq!(translate(&s, &p, "gta6", &line, false, good(0)).unwrap(), (v(&["سرور"]), false));
        assert_eq!(p.lines.load(Relaxed), 0);
        // no answer, or it has no time: the phone's, shown only
        for code in [0, 429, 408, 500, 503] {
            let (out, rough) = translate(&Server::default(), &p, "gta6", &line, false, bad(code)).unwrap();
            assert!(rough && out[0].starts_with("گوشی"), "{code}");
        }
        // the server's own no (no subscription, another login) is nobody else's to answer
        for code in [402, 403, 422] {
            assert!(translate(&Server::default(), &p, "gta6", &line, false, bad(code)).is_err(), "{code}");
        }
    }

    #[test]
    fn f271_a_slow_servers_answer_is_there_the_next_time() {
        let (s, p, line) = (Server::default(), Fake::new(), v(&["Where were you?"]));
        p.up.store(true, Relaxed);
        let t0 = Instant::now();
        let first = translate(&s, &p, "rdr2", &line, false, good(150)).unwrap();
        assert!(first.1 && t0.elapsed() < Duration::from_millis(120), "its words are up: nothing is waited for");
        std::thread::sleep(Duration::from_millis(260));
        assert_eq!(translate(&s, &p, "rdr2", &line, false, |_| panic!("not asked again")).unwrap(), (v(&["سرور"]), false));
        assert!(translate(&s, &p, "gowr", &line, false, bad(0)).unwrap().1, "another game's line is another line");
    }

    #[test]
    fn f271_while_the_server_is_down_nothing_is_waited_for() {
        let s = Server::default();
        let now = Instant::now();
        assert_eq!(s.patience(now), PATIENCE);
        s.failed(now);
        assert_eq!(s.patience(now + DOWN - Duration::from_millis(1)), Duration::ZERO);
        assert_eq!(s.patience(now + DOWN), PATIENCE);
        s.heard("gta6", &v(&["a"]), &Ok(Answer { out: v(&["b"]), ..Answer::default() }), Duration::from_millis(900));
        assert_eq!(s.patience(now), PATIENCE, "it answers again");
    }

    #[test]
    fn f271_a_full_cap_a_lines_own_words_and_another_game() {
        let (p, two) = (Fake::new(), v(&["Meet Lucia at the pier.", "the pier"]));
        let capped = |t: Vec<String>| Ok(Answer { out: t, reason: "day".into(), rough: false });
        let (out, rough) = translate(&Server::default(), &p, "gta6", &two, false, capped).unwrap();
        assert!(rough && out[0].starts_with("گوشی") && out[1] == "the pier", "{out:?}");
        // English without a reason is the server's word: a name
        let (out, rough) = translate(&Server::default(), &p, "gta6", &v(&["Vapid"]), false, |t| Ok(Answer { out: t, ..Answer::default() })).unwrap();
        assert!(!rough && out == ["Vapid"]);
        // any other game: the phone alone, and nothing of it is sent
        let (out, rough) = translate(&Server::default(), &p, OTHER, &v(&["Run!"]), false, |_| panic!("sent")).unwrap();
        assert!(rough && out[0].starts_with("گوشی"));
        // what it cannot say stays the game's own English, and is not kept
        assert_eq!(translate(&Server::default(), &p, OTHER, &v(&["???"]), false, |_| panic!("sent")).unwrap(), (v(&["???"]), true));
        p.ready.store(false, Relaxed);
        assert!(translate(&Server::default(), &p, OTHER, &v(&["Run!"]), false, |_| panic!("sent")).is_err());
    }
}
