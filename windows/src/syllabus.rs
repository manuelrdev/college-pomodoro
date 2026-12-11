//! Syllabus import: reads the "college-pomodoro-syllabus" JSON an AI produces from a
//! syllabus PDF (see shared/syllabus-prompt.md) and adds the semester, courses and
//! every assignment / exam / quiz as tasks. Re-importing the same file adds nothing.
use crate::model::*;
use crate::store::Store;
use serde_json::Value;
use std::collections::HashSet;

pub const PROMPT_MD: &str = include_str!("../../shared/syllabus-prompt.md");
const COLORS: [&str; 10] = ["#80CBC4", "#F48FB1", "#90CAF9", "#FFCC80", "#A5D6A7", "#CE93D8", "#EF9A9A", "#B0BEC5", "#FFF59D", "#80DEEA"];

#[derive(Debug, Default, PartialEq)]
pub struct Summary {
    pub semester: String,
    pub courses_created: usize,
    pub courses_matched: usize,
    pub tasks_added: usize,
    pub duplicates: usize,
    pub undated: usize,
    /// Existing items that gained subtasks or a start date from this file.
    pub updated: usize,
}

impl Summary {
    pub fn message(&self) -> String {
        let mut s = format!("Imported {} item{} into {}", self.tasks_added, if self.tasks_added == 1 { "" } else { "s" }, self.semester);
        let courses = self.courses_created + self.courses_matched;
        s += &format!(" ({} course{}", courses, if courses == 1 { "" } else { "s" });
        if self.courses_created > 0 {
            s += &format!(", {} new", self.courses_created);
        }
        s += ").";
        if self.updated > 0 {
            s += &format!(" {} existing item{} got new subtasks or dates.", self.updated, if self.updated == 1 { "" } else { "s" });
        }
        if self.duplicates > 0 {
            s += &format!(" {} already there, skipped.", self.duplicates);
        }
        if self.undated > 0 {
            s += &format!(" {} without a date went to Someday.", self.undated);
        }
        s
    }
}

/// Accepts the bare JSON or a whole AI answer (code fences / text around it).
pub fn parse(text: &str) -> Result<Value, String> {
    let t = text.trim().trim_start_matches('\u{feff}');
    let v: Value = match serde_json::from_str(t) {
        Ok(v) => v,
        Err(_) => {
            let (Some(a), Some(b)) = (t.find('{'), t.rfind('}')) else {
                return Err("This file doesn't contain JSON. Save only the JSON block the AI produced.".into());
            };
            serde_json::from_str(&t[a..=b]).map_err(|e| format!("The JSON in this file isn't valid ({e}). Ask the AI to output valid JSON only."))?
        }
    };
    if v.get("courses").and_then(Value::as_array).is_none() {
        return Err("This isn't a College Pomodoro syllabus file: it has no \"courses\" list.".into());
    }
    if let Some(f) = v.get("format").and_then(Value::as_str) {
        if f != "college-pomodoro-syllabus" {
            return Err(format!("Unknown file format \"{f}\"."));
        }
    }
    Ok(v)
}

fn kind_of(k: &str) -> StudyType {
    match k.trim().to_lowercase().as_str() {
        "exam" | "midterm" | "final" | "quiz" | "test" => StudyType::Test,
        "study" => StudyType::WeekStudy,
        _ => StudyType::Task,
    }
}

fn default_pomodoros(k: &str) -> i64 {
    match k.trim().to_lowercase().as_str() {
        "final" => 5,
        "exam" | "midterm" | "paper" | "project" => 4,
        "lab" | "presentation" => 3,
        "reading" => 1,
        _ => 2,
    }
}

fn default_priority(k: &str) -> Priority {
    match k.trim().to_lowercase().as_str() {
        "exam" | "midterm" | "final" => Priority::High,
        "reading" | "other" => Priority::Low,
        _ => Priority::Medium,
    }
}

fn priority_of(p: &str) -> Option<Priority> {
    match p.trim().to_lowercase().as_str() {
        "high" => Some(Priority::High),
        "medium" => Some(Priority::Medium),
        "low" => Some(Priority::Low),
        "none" => Some(Priority::None),
        _ => None,
    }
}

fn valid_day(s: &str) -> Option<String> {
    let s = s.trim();
    let d = chrono::NaiveDate::parse_from_str(s.get(..10).unwrap_or(s), "%Y-%m-%d").ok()?;
    Some(d.format("%Y-%m-%d").to_string())
}

fn valid_hex(s: &str) -> Option<String> {
    let s = s.trim();
    (s.len() == 7 && s.starts_with('#') && s[1..].chars().all(|c| c.is_ascii_hexdigit())).then(|| s.to_uppercase())
}

fn s(v: &Value, k: &str) -> String {
    v.get(k).and_then(Value::as_str).unwrap_or("").trim().to_string()
}

fn subtasks_of(it: &Value) -> Vec<Subtask> {
    it["subtasks"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|x| {
                    let (title, due) = match x {
                        Value::String(t) => (t.trim().to_string(), None),
                        _ => (s(x, "title"), valid_day(&s(x, "due"))),
                    };
                    (!title.is_empty()).then(|| Subtask { id: uuid::Uuid::new_v4().to_string(), title: title.chars().take(160).collect(), done: false, due })
                })
                .collect()
        })
        .unwrap_or_default()
}

pub fn import(store: &Store, v: &Value) -> Result<Summary, String> {
    let err = |e: rusqlite::Error| e.to_string();
    let load = |table: &str| -> Vec<(String, Value)> { store.all(table).into_iter().map(|r| (r.id, r.data)).collect() };
    let semesters = load(SEMESTERS);
    let courses = load(COURSES);
    let tasks = load(TASKS);

    let mut sum = Summary { semester: s(v, "semester"), ..Default::default() };
    if sum.semester.is_empty() {
        sum.semester = "Imported".into();
    }
    let sem_id = match semesters.iter().find(|(_, d)| s(d, "name").eq_ignore_ascii_case(&sum.semester)) {
        Some((id, _)) => id.clone(),
        None => {
            let id = uuid::Uuid::new_v4().to_string();
            let order = semesters.iter().filter_map(|(_, d)| d["sort_order"].as_i64()).max().unwrap_or(0) + 1;
            let sem = Semester { id: id.clone(), name: sum.semester.clone(), is_expanded: true, sort_order: order };
            store.put(SEMESTERS, &id, serde_json::to_value(&sem).unwrap()).map_err(err)?;
            id
        }
    };
    let mut course_count = courses.len();
    let mut course_order = courses.iter().filter_map(|(_, d)| d["sort_order"].as_i64()).max().unwrap_or(0);
    let mut task_order = tasks.iter().filter_map(|(_, d)| d["sort_order"].as_i64()).max().unwrap_or(0);

    for c in v["courses"].as_array().unwrap() {
        let name = s(c, "name");
        if name.is_empty() {
            continue;
        }
        let existing = courses.iter().find(|(_, d)| s(d, "semester_id") == sem_id && s(d, "name").eq_ignore_ascii_case(&name));
        let course_id = match existing {
            Some((id, _)) => {
                sum.courses_matched += 1;
                id.clone()
            }
            None => {
                let id = uuid::Uuid::new_v4().to_string();
                course_order += 1;
                let color = valid_hex(&s(c, "color")).unwrap_or_else(|| COLORS[course_count % COLORS.len()].into());
                course_count += 1;
                let course = Course { id: id.clone(), semester_id: sem_id.clone(), name: name.clone(), color_hex: color, is_visible: true, sort_order: course_order };
                store.put(COURSES, &id, serde_json::to_value(&course).unwrap()).map_err(err)?;
                sum.courses_created += 1;
                id
            }
        };
        let mut seen: HashSet<(String, String)> = HashSet::new();
        let existing: Vec<(String, Task)> = tasks
            .iter()
            .filter(|(_, d)| d["course_id"].as_str() == Some(course_id.as_str()))
            .filter_map(|(id, d)| serde_json::from_value::<Task>(d.clone()).ok().map(|t| (id.clone(), t)))
            .collect();
        let code = s(c, "code");
        for it in c["items"].as_array().cloned().unwrap_or_default() {
            let title = s(&it, "title");
            if title.is_empty() {
                continue;
            }
            let kind = s(&it, "kind");
            let due = valid_day(&s(&it, "due"));
            let start = valid_day(&s(&it, "start")).filter(|st| due.as_ref().is_some_and(|d| st < d));
            let subtasks = subtasks_of(&it);
            let key = (title.to_lowercase(), due.clone().unwrap_or_default());
            if !seen.insert(key.clone()) {
                sum.duplicates += 1;
                continue;
            }
            if let Some((id, old)) = existing.iter().find(|(_, t)| (t.title.to_lowercase(), t.due_date.clone().unwrap_or_default()) == key) {
                // Already imported: add what the new file knows that the item doesn't.
                let mut t = old.clone();
                let mut changed = false;
                if t.start_date.is_none() && start.is_some() {
                    t.start_date = start.clone();
                    changed = true;
                }
                for st in &subtasks {
                    if !t.subtasks.iter().any(|x| x.title.eq_ignore_ascii_case(&st.title)) {
                        t.subtasks.push(st.clone());
                        changed = true;
                    }
                }
                if changed {
                    store.put(TASKS, id, serde_json::to_value(&t).unwrap()).map_err(err)?;
                    sum.updated += 1;
                } else {
                    sum.duplicates += 1;
                }
                continue;
            }
            let mut notes = Vec::new();
            let time = s(&it, "time");
            if !time.is_empty() {
                notes.push(format!("At {time}."));
            }
            let n = s(&it, "notes");
            if !n.is_empty() {
                notes.push(n);
            }
            if !code.is_empty() {
                notes.push(format!("({code})"));
            }
            if due.is_none() {
                sum.undated += 1;
            }
            task_order += 1;
            let task = Task {
                course_id: Some(course_id.clone()),
                title: title.chars().take(120).collect(),
                kind: kind_of(&kind),
                priority: priority_of(&s(&it, "priority")).unwrap_or_else(|| default_priority(&kind)),
                estimated_pomodoros: it["pomodoros"].as_i64().unwrap_or_else(|| default_pomodoros(&kind)).clamp(1, 5),
                is_someday: due.is_none(),
                due_date: due,
                start_date: start,
                subtasks,
                notes: notes.join(" "),
                sort_order: task_order,
                ..Default::default()
            };
            store.put(TASKS, &uuid::Uuid::new_v4().to_string(), serde_json::to_value(&task).unwrap()).map_err(err)?;
            sum.tasks_added += 1;
        }
    }
    Ok(sum)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn example_imports_once() {
        let dir = std::env::temp_dir().join(format!("cpomo-syl-{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&dir).unwrap();
        let store = Store::open(&dir.join("t.db")).unwrap();
        let text = format!("Here you go:\n```json\n{}\n```", include_str!("../../shared/syllabus-example.json"));
        let v = parse(&text).unwrap();
        let a = import(&store, &v).unwrap();
        assert_eq!(a, Summary { semester: "Spring 2027".into(), courses_created: 2, courses_matched: 0, tasks_added: 7, duplicates: 0, undated: 1, updated: 0 });
        let b = import(&store, &v).unwrap();
        assert_eq!((b.tasks_added, b.duplicates, b.courses_matched, b.updated), (0, 7, 2, 0));
        // An improved file adds the new subtask to the existing week instead of duplicating it.
        let mut v2 = v.clone();
        v2["courses"][0]["items"][0]["subtasks"].as_array_mut().unwrap().push(serde_json::json!({"title": "Linear & quadratic inequalities", "due": "2026-12-11"}));
        let c = import(&store, &v2).unwrap();
        assert_eq!((c.tasks_added, c.updated, c.duplicates), (0, 1, 6));
        let tasks: Vec<Task> = store.all(TASKS).into_iter().map(|r| serde_json::from_value(r.data).unwrap()).collect();
        let mid = tasks.iter().find(|t| t.title == "Midterm 1").unwrap();
        assert_eq!((mid.kind, mid.priority, mid.due_date.as_deref()), (StudyType::Test, Priority::High, Some("2027-02-25")));
        assert!(mid.notes.starts_with("At 18:30."));
        assert!(tasks.iter().any(|t| t.title == "Group project" && t.is_someday));
        let week = tasks.iter().find(|t| t.title.starts_with("Week 1")).unwrap();
        assert_eq!((week.kind, week.start_date.as_deref(), week.subtasks.len()), (StudyType::WeekStudy, Some("2026-12-08"), 5));
        assert_eq!(week.subtasks[0].due.as_deref(), Some("2026-12-08"));
        assert_eq!(week.span().map(|(a, b)| (b - a).num_days()), Some(6));
        assert!(parse("{\"hello\": 1}").is_err());
        let _ = std::fs::remove_dir_all(dir);
    }
}
