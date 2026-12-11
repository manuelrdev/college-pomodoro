//! Shared data model (see docs/PROTOCOL.md). Field names are the wire/JSON names.
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

pub const SEMESTERS: &str = "semesters";
pub const COURSES: &str = "courses";
pub const TASKS: &str = "tasks";
pub const FOCUS_SESSIONS: &str = "focus_sessions";
pub const SETTINGS: &str = "settings";
pub const PROFILE: &str = "profile";
pub const ALL_TABLES: [&str; 6] = [SEMESTERS, COURSES, TASKS, FOCUS_SESSIONS, SETTINGS, PROFILE];

/// One row of the generic `records` table, also the sync wire format.
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
pub struct Record {
    pub table: String,
    pub id: String,
    pub updated_at: i64,
    pub origin: String,
    pub deleted: bool,
    pub data: serde_json::Value,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Semester {
    #[serde(skip)]
    pub id: String,
    pub name: String,
    pub is_expanded: bool,
    pub sort_order: i64,
}
impl Default for Semester {
    fn default() -> Self {
        Self { id: String::new(), name: String::new(), is_expanded: true, sort_order: 0 }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Course {
    #[serde(skip)]
    pub id: String,
    pub semester_id: String,
    pub name: String,
    pub color_hex: String,
    pub is_visible: bool,
    pub sort_order: i64,
}
impl Default for Course {
    fn default() -> Self {
        Self {
            id: String::new(),
            semester_id: String::new(),
            name: String::new(),
            color_hex: "#80CBC4".into(),
            is_visible: true,
            sort_order: 0,
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum StudyType {
    #[default]
    Task,
    Test,
    WeekStudy,
}
impl StudyType {
    pub fn label(self) -> &'static str {
        match self {
            StudyType::Task => "Task",
            StudyType::Test => "Test",
            StudyType::WeekStudy => "Week Study",
        }
    }
    pub fn from_index(i: i32) -> Self {
        match i {
            1 => StudyType::Test,
            2 => StudyType::WeekStudy,
            _ => StudyType::Task,
        }
    }
    pub fn index(self) -> i32 {
        match self {
            StudyType::Task => 0,
            StudyType::Test => 1,
            StudyType::WeekStudy => 2,
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq, Default, PartialOrd, Ord)]
#[serde(rename_all = "snake_case")]
pub enum Priority {
    #[default]
    None,
    Low,
    Medium,
    High,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Task {
    #[serde(skip)]
    pub id: String,
    pub course_id: Option<String>,
    pub title: String,
    #[serde(rename = "type")]
    pub kind: StudyType,
    pub priority: Priority,
    pub estimated_pomodoros: i64,
    pub completed_pomodoros: i64,
    pub due_date: Option<String>,
    pub is_completed: bool,
    pub completed_at: Option<i64>,
    pub is_someday: bool,
    pub notes: String,
    pub sort_order: i64,
    /// First day of a multi-day item (YYYY-MM-DD); the item spans start…due on the calendar.
    pub start_date: Option<String>,
    /// Step-by-step checklist under the item (e.g. the days of a study week).
    pub subtasks: Vec<Subtask>,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Default)]
#[serde(default)]
pub struct Subtask {
    pub id: String,
    pub title: String,
    pub done: bool,
    pub due: Option<String>,
}

impl Task {
    /// Days the item covers on the calendar: start…due when a start is set, a whole
    /// week (due…due+6) for Week Study items without one, otherwise just the due day.
    pub fn span(&self) -> Option<(chrono::NaiveDate, chrono::NaiveDate)> {
        let day = |s: &str| chrono::NaiveDate::parse_from_str(s.get(..10).unwrap_or(s), "%Y-%m-%d").ok();
        let end = day(self.due_date.as_deref()?)?;
        if let Some(s) = self.start_date.as_deref().and_then(day) {
            if s < end {
                return Some((s, end));
            }
        }
        if self.kind == StudyType::WeekStudy {
            return Some((end, end + chrono::Duration::days(6)));
        }
        Some((end, end))
    }
    pub fn is_multi_day(&self) -> bool {
        self.span().map(|(a, b)| a != b).unwrap_or(false)
    }
    pub fn subtasks_done(&self) -> usize {
        self.subtasks.iter().filter(|s| s.done).count()
    }
}
impl Default for Task {
    fn default() -> Self {
        Self {
            id: String::new(),
            course_id: None,
            title: String::new(),
            kind: StudyType::Task,
            priority: Priority::None,
            estimated_pomodoros: 1,
            completed_pomodoros: 0,
            due_date: None,
            is_completed: false,
            completed_at: None,
            is_someday: false,
            notes: String::new(),
            sort_order: 0,
            start_date: None,
            subtasks: Vec::new(),
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum SessionMode {
    #[default]
    Pomodoro,
    ShortBreak,
    LongBreak,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Default)]
#[serde(default)]
pub struct FocusSession {
    #[serde(skip)]
    pub id: String,
    pub task_id: Option<String>,
    pub course_id: Option<String>,
    pub mode: SessionMode,
    pub duration_seconds: i64,
    pub started_at: i64,
    pub ended_at: i64,
    pub background_id: String,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Settings {
    pub play_completion_sound: bool,
    pub add_new_tasks_on_top: bool,
    pub enable_focus_ranking: bool,
    pub enable_forest: bool,
    pub enable_group: bool,
    pub pomodoro_minutes: i64,
    pub short_break_minutes: i64,
    pub long_break_minutes: i64,
    pub long_break_after: i64,
    pub auto_start_next_pomodoro: bool,
    pub auto_start_break: bool,
    pub disable_break: bool,
    pub alarm_sound: String,
    pub alarm_volume: f64,
    pub white_noise: String,
    pub white_noise_volume: f64,
    pub visible_smart_lists: BTreeMap<String, bool>,
    pub theme_mode: String,
    pub color_source: String,
    pub sync_theme_globally: bool,
    pub rotate_background_every_session: bool,
    pub selected_background_id: String,
    /// Sidebar drawn as a separate rounded glass panel instead of edge to edge.
    pub floating_sidebar: bool,
}

pub const DEFAULTS_JSON: &str = include_str!("../../shared/defaults.json");

impl Default for Settings {
    fn default() -> Self {
        // Parsed field-by-field (SettingsRaw) so this never recurses into `Default`.
        serde_json::from_str::<SettingsRaw>(DEFAULTS_JSON)
            .expect("shared/defaults.json is valid")
            .0
    }
}

/// Helper to parse the shared defaults file without recursing into `Default`.
struct SettingsRaw(Settings);
impl<'de> Deserialize<'de> for SettingsRaw {
    fn deserialize<D: serde::Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
        let v = serde_json::Value::deserialize(d)?;
        let o = v.as_object().ok_or_else(|| serde::de::Error::custom("object"))?;
        let b = |k: &str| o.get(k).and_then(|x| x.as_bool()).unwrap_or(false);
        let i = |k: &str| o.get(k).and_then(|x| x.as_i64()).unwrap_or(0);
        let f = |k: &str| o.get(k).and_then(|x| x.as_f64()).unwrap_or(0.0);
        let s = |k: &str| o.get(k).and_then(|x| x.as_str()).unwrap_or("").to_string();
        let lists = o
            .get("visible_smart_lists")
            .and_then(|x| x.as_object())
            .map(|m| m.iter().map(|(k, v)| (k.clone(), v.as_bool().unwrap_or(false))).collect())
            .unwrap_or_default();
        Ok(SettingsRaw(Settings {
            play_completion_sound: b("play_completion_sound"),
            add_new_tasks_on_top: b("add_new_tasks_on_top"),
            enable_focus_ranking: b("enable_focus_ranking"),
            enable_forest: b("enable_forest"),
            enable_group: b("enable_group"),
            pomodoro_minutes: i("pomodoro_minutes"),
            short_break_minutes: i("short_break_minutes"),
            long_break_minutes: i("long_break_minutes"),
            long_break_after: i("long_break_after"),
            auto_start_next_pomodoro: b("auto_start_next_pomodoro"),
            auto_start_break: b("auto_start_break"),
            disable_break: b("disable_break"),
            alarm_sound: s("alarm_sound"),
            alarm_volume: f("alarm_volume"),
            white_noise: s("white_noise"),
            white_noise_volume: f("white_noise_volume"),
            visible_smart_lists: lists,
            theme_mode: s("theme_mode"),
            color_source: s("color_source"),
            sync_theme_globally: b("sync_theme_globally"),
            rotate_background_every_session: b("rotate_background_every_session"),
            selected_background_id: s("selected_background_id"),
            floating_sidebar: b("floating_sidebar"),
        }))
    }
}

impl Settings {
    pub fn list_visible(&self, key: &str) -> bool {
        self.visible_smart_lists.get(key).copied().unwrap_or(false)
    }
    /// Merge a possibly partial JSON object over defaults.
    pub fn from_json(v: &serde_json::Value) -> Settings {
        let mut base = serde_json::to_value(Settings::default()).unwrap();
        if let (Some(b), Some(o)) = (base.as_object_mut(), v.as_object()) {
            for (k, val) in o {
                if k == "visible_smart_lists" {
                    if let (Some(bl), Some(ol)) = (
                        b.get_mut(k).and_then(|x| x.as_object_mut()),
                        val.as_object(),
                    ) {
                        for (lk, lv) in ol {
                            bl.insert(lk.clone(), lv.clone());
                        }
                        continue;
                    }
                }
                b.insert(k.clone(), val.clone());
            }
        }
        serde_json::from_value(base).unwrap_or_default()
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Default)]
#[serde(default)]
pub struct Profile {
    pub username: String,
    pub avatar_jpeg_b64: String,
    /// "high_school" | "college" | "" (not answered)
    pub education: String,
    /// Degree / programme name when education == "college".
    pub degree_name: String,
}

impl Profile {
    /// Line shown under the name, e.g. "College · Electrical Engineering".
    pub fn subtitle(&self) -> String {
        match self.education.as_str() {
            "high_school" => "High school student".into(),
            "college" if !self.degree_name.trim().is_empty() => format!("College · {}", self.degree_name.trim()),
            "college" => "College student".into(),
            _ => String::new(),
        }
    }
}
