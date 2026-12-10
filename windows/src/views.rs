//! In-memory snapshot of the store plus smart-list filtering and metrics.
use crate::model::*;
use crate::store::Store;
use chrono::{Datelike, Local, NaiveDate, TimeZone};

pub const SMART_LISTS: [(&str, &str); 13] = [
    ("today", "Today"),
    ("tomorrow", "Tomorrow"),
    ("this_week", "This Week"),
    ("next_7_days", "Next 7 Days"),
    ("planned", "Planned"),
    ("someday", "Someday"),
    ("events", "Events"),
    ("completed", "Completed"),
    ("overdue", "Overdue"),
    ("all", "All"),
    ("high_priority", "High Priority"),
    ("medium_priority", "Medium Priority"),
    ("low_priority", "Low Priority"),
];

#[derive(Clone, Default)]
pub struct Data {
    pub semesters: Vec<Semester>,
    pub courses: Vec<Course>,
    pub tasks: Vec<Task>,
    pub sessions: Vec<FocusSession>,
    pub settings: Settings,
    pub profile: Profile,
}

fn typed<T: serde::de::DeserializeOwned + Default>(store: &Store, table: &str, set_id: impl Fn(&mut T, String)) -> Vec<T> {
    store
        .all(table)
        .into_iter()
        .map(|r| {
            let mut v: T = serde_json::from_value(r.data).unwrap_or_default();
            set_id(&mut v, r.id);
            v
        })
        .collect()
}

impl Data {
    pub fn load(store: &Store) -> Data {
        let mut semesters = typed::<Semester>(store, SEMESTERS, |s, id| s.id = id);
        semesters.sort_by(|a, b| a.sort_order.cmp(&b.sort_order).then(a.name.cmp(&b.name)));
        let mut courses = typed::<Course>(store, COURSES, |s, id| s.id = id);
        courses.sort_by(|a, b| a.sort_order.cmp(&b.sort_order).then(a.name.cmp(&b.name)));
        let tasks = typed::<Task>(store, TASKS, |s, id| s.id = id);
        let mut sessions = typed::<FocusSession>(store, FOCUS_SESSIONS, |s, id| s.id = id);
        sessions.sort_by_key(|s| s.started_at);
        let settings = store.get(SETTINGS, "settings").filter(|r| !r.deleted).map(|r| Settings::from_json(&r.data)).unwrap_or_default();
        let profile = store.get(PROFILE, "profile").and_then(|r| serde_json::from_value(r.data).ok()).unwrap_or_default();
        Data { semesters, courses, tasks, sessions, settings, profile }
    }

    pub fn course(&self, id: &Option<String>) -> Option<&Course> {
        id.as_ref().and_then(|id| self.courses.iter().find(|c| &c.id == id))
    }

    pub fn task(&self, id: &str) -> Option<&Task> {
        self.tasks.iter().find(|t| t.id == id)
    }

    fn course_visible(&self, t: &Task) -> bool {
        match self.course(&t.course_id) {
            Some(c) => c.is_visible && self.semesters.iter().any(|s| s.id == c.semester_id),
            None => true,
        }
    }

    /// Does `t` belong in the list `key` (`course:<id>` for a course)?
    pub fn in_list(&self, key: &str, t: &Task, today: NaiveDate) -> bool {
        let due = t.due_date.as_deref().and_then(|d| NaiveDate::parse_from_str(&d[..d.len().min(10)], "%Y-%m-%d").ok());
        if key == "completed" {
            return t.is_completed && self.course_visible(t);
        }
        if t.is_completed {
            return false;
        }
        if let Some(cid) = key.strip_prefix("course:") {
            return t.course_id.as_deref() == Some(cid);
        }
        if !self.course_visible(t) {
            return false;
        }
        let week_start = today - chrono::Duration::days(today.weekday().num_days_from_sunday() as i64);
        match key {
            "today" => due == Some(today),
            "tomorrow" => due == Some(today + chrono::Duration::days(1)),
            "this_week" => due.map(|d| d >= week_start && d < week_start + chrono::Duration::days(7)).unwrap_or(false),
            "next_7_days" => due.map(|d| d >= today && d < today + chrono::Duration::days(7)).unwrap_or(false),
            "planned" => due.is_some() && !t.is_someday,
            "someday" => t.is_someday,
            "events" => t.kind != StudyType::Task,
            "overdue" => due.map(|d| d < today).unwrap_or(false),
            "all" => true,
            "high_priority" => t.priority == Priority::High,
            "medium_priority" => t.priority == Priority::Medium,
            "low_priority" => t.priority == Priority::Low,
            _ => false,
        }
    }

    pub fn list(&self, key: &str, query: &str) -> Vec<&Task> {
        let today = Local::now().date_naive();
        let q = query.trim().to_lowercase();
        self.tasks
            .iter()
            .filter(|t| self.in_list(key, t, today))
            .filter(|t| {
                q.is_empty()
                    || t.title.to_lowercase().contains(&q)
                    || self.course(&t.course_id).map(|c| c.name.to_lowercase().contains(&q)).unwrap_or(false)
            })
            .collect()
    }

    pub fn remaining_minutes(&self, tasks: &[&Task]) -> i64 {
        tasks
            .iter()
            .filter(|t| !t.is_completed)
            .map(|t| (t.estimated_pomodoros - t.completed_pomodoros).max(0) * self.settings.pomodoro_minutes)
            .sum()
    }

    pub fn focus_seconds_for(&self, tasks: &[&Task]) -> i64 {
        self.sessions
            .iter()
            .filter(|s| s.mode == SessionMode::Pomodoro && tasks.iter().any(|t| s.task_id.as_deref() == Some(&t.id)))
            .map(|s| s.duration_seconds)
            .sum()
    }

    /// (estimated minutes, tasks left, elapsed seconds, completed count) for a list.
    pub fn metrics(&self, key: &str) -> (i64, usize, i64, usize) {
        let open = self.list(key, "");
        let today = Local::now().date_naive();
        let completed = self
            .tasks
            .iter()
            .filter(|t| t.is_completed)
            .filter(|t| {
                let mut as_open = (*t).clone();
                as_open.is_completed = false;
                let done_today = t.completed_at.map(|ms| local_date(ms) == today).unwrap_or(false);
                self.in_list(key, &as_open, today) || (key == "today" && done_today)
            })
            .count();
        let mut scope: Vec<&Task> = open.clone();
        scope.extend(self.tasks.iter().filter(|t| t.is_completed && {
            let mut o = (*t).clone();
            o.is_completed = false;
            self.in_list(key, &o, today)
        }));
        (self.remaining_minutes(&open), open.len(), self.focus_seconds_for(&scope), completed)
    }

    pub fn focus_sessions_on(&self, day: NaiveDate) -> Vec<&FocusSession> {
        self.sessions.iter().filter(|s| s.mode == SessionMode::Pomodoro && local_date(s.started_at) == day).collect()
    }
}

pub fn local_date(ms: i64) -> NaiveDate {
    Local.timestamp_millis_opt(ms).single().map(|d| d.date_naive()).unwrap_or_default()
}

pub fn fmt_minutes(m: i64) -> String {
    if m < 60 {
        format!("{m}m")
    } else if m % 60 == 0 {
        format!("{}h", m / 60)
    } else {
        format!("{}h {}m", m / 60, m % 60)
    }
}

pub fn fmt_relative(ms: i64) -> String {
    let d = (crate::store::now_ms() - ms) / 1000;
    match d {
        i64::MIN..=9 => "just now".into(),
        10..=59 => format!("{d}s ago"),
        60..=3599 => format!("{}m ago", d / 60),
        3600..=86399 => format!("{}h ago", d / 3600),
        _ => format!("{}d ago", d / 86400),
    }
}
