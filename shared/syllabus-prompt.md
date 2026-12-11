# Convert my syllabus into a College Pomodoro import file

You are helping a student load a course syllabus into **College Pomodoro**, a study planner. The student attached (or pasted) one or more syllabi. Read them carefully and produce **one JSON file** in the exact format below. College Pomodoro reads this file and puts every assignment, exam, quiz and other deliverable on the student's calendar automatically.

## What to output

- Output **only** the JSON, inside a single code block marked `json`, so the student can save it as a `.json` file. No text before or after it.
- The JSON must be valid. Use double quotes, no comments, no trailing commas.
- If several syllabi are attached, put each course in the `courses` list of the same file.

## The format

```json
{
  "format": "college-pomodoro-syllabus",
  "version": 1,
  "semester": "Spring 2027",
  "courses": [
    {
      "name": "Calculus 1",
      "code": "MATH 151",
      "items": [
        {
          "title": "Week 1: Equations & exponents",
          "kind": "study",
          "start": "2026-12-08",
          "due": "2026-12-14",
          "pomodoros": 4,
          "priority": "medium",
          "subtasks": [
            { "title": "Factoring & negative/fractional exponent drills", "due": "2026-12-08" },
            { "title": "Prof. Leonard 11.3 (1st half): Quadratic equations", "due": "2026-12-09" },
            { "title": "Finish 11.3 + 10 quadratic & rational equations", "due": "2026-12-10" }
          ]
        },
        {
          "title": "Quiz 1: Limits",
          "kind": "quiz",
          "due": "2027-01-28",
          "time": "10:00",
          "pomodoros": 2,
          "priority": "medium",
          "notes": "Sections 2.1–2.3. Worth 2% of the grade. In class."
        }
      ]
    }
  ]
}
```

### Top-level fields

| Field | Required | Meaning |
| --- | --- | --- |
| `format` | yes | Always the text `"college-pomodoro-syllabus"`. |
| `version` | yes | Always the number `1`. |
| `semester` | yes | The term as the school names it, for example `"Fall 2026"` or `"Spring 2027"`. Use the dates in the syllabus to work it out. |
| `courses` | yes | One entry per course. |

### Course fields

| Field | Required | Meaning |
| --- | --- | --- |
| `name` | yes | The course title, short and readable, for example `"Calculus 1"` or `"AC Circuit Analysis"`. Do not include the section number. |
| `code` | no | The catalogue code, for example `"MATH 151"`. |
| `color` | no | A hex colour such as `"#90CAF9"`. Leave it out and the app picks one. |
| `items` | yes | Every dated or graded deliverable in the course. |

### Item fields

| Field | Required | Meaning |
| --- | --- | --- |
| `title` | yes | Short and specific: `"Homework 3"`, `"Midterm 1"`, `"Lab 4: Op-amps report"`, `"Final project proposal"`. Start with the kind and number used in the syllabus. |
| `kind` | yes | One of `"assignment"`, `"homework"`, `"exam"`, `"midterm"`, `"final"`, `"quiz"`, `"lab"`, `"project"`, `"paper"`, `"presentation"`, `"reading"`, `"study"`, `"other"`. |
| `due` | no | The due or exam date as `"YYYY-MM-DD"`, with a four-digit year. For a week or other multi-day item, the **last** day. Leave it out (do not guess) if the syllabus gives no date; the app files it under *Someday*. |
| `start` | no | For a week or other multi-day item only: the **first** day, `"YYYY-MM-DD"`. The app draws one bar across every day from `start` to `due`. |
| `time` | no | 24-hour time `"HH:MM"` if the syllabus states one. |
| `pomodoros` | no | Estimated 25-minute focus sessions needed, a whole number from 1 to 5. See the guide below. |
| `priority` | no | `"high"`, `"medium"`, `"low"` or `"none"`. See the guide below. |
| `notes` | no | Useful details in one or two sentences: topics or chapters covered, weight in the grade, location, submission method, allowed materials. |
| `subtasks` | no | The smaller steps inside this item, in order, so the student can tick them off one by one. Each is `{ "title": "...", "due": "YYYY-MM-DD" }`; `due` is optional (the day that step is scheduled, if given). |

## Subtasks and study weeks

**Always check whether the syllabus breaks the work into smaller steps.** Many do not — then leave `subtasks` out. When it does, keep those steps as subtasks instead of separate items:

- A **weekly plan or daily schedule** (e.g. "Week 1 · Tue: factoring drills · Wed: Prof. Leonard 11.3 · Thu: …", a checklist, readings or videos per day, practice problems, weekly goals): create **one item per week per course** with `"kind": "study"`, the week's title (e.g. `"Week 1: Equations & exponents"`), `start` = first day of that week and `due` = last day, and put that course's steps for the week in `subtasks`, each with the day it is scheduled as `due`. Include weekly goals and listed practice/video links as subtasks too (title only, no URL).
- A **project or paper with milestones** (proposal, outline, draft, final): one item for the deliverable, with the milestones as subtasks.
- If one schedule mixes two courses (e.g. lines tagged CALC and LOGIC), put each step under the course it belongs to.
- Graded quizzes, exams and assignments stay their own items even if they also appear in a weekly plan, so they show as deadlines.

## Rules

1. **Include every graded or dated deliverable**: homework, problem sets, quizzes, exams, midterms, finals, labs and lab reports, projects and their milestones, papers, presentations, discussion posts, and required readings that have a date.
2. **Expand repeating items.** "Weekly quiz every Friday from Jan 16 to Apr 24" becomes one item per Friday with its own date and number ("Quiz 1", "Quiz 2", …). Skip dates the syllabus marks as holidays or breaks.
3. **Use the course schedule table** when there is one; it usually has the real dates. If a date says "Week 5 Tuesday", convert it to a calendar date using the term start date in the syllabus.
4. **Years:** use the year of the term. For a term that crosses New Year, January dates belong to the later year.
5. **Never invent** a deliverable, a date or a time. If something is announced as "TBA", include it without `due` and write "Date TBA" in `notes`.
6. **Do not include** class meetings, office hours, lectures without a deliverable, or grading policy text as items.
7. **Pomodoros (25-minute sessions):** quiz 2, homework or problem set 2–3, lab report 3, reading 1, midterm 4, final exam 5, paper or project milestone 4–5, presentation 3. Use a smaller number for small weekly items.
8. **Priority:** final, midterm or anything worth 15% or more → `"high"`; quizzes, labs, homework and projects worth 5–15% → `"medium"`; readings and small items → `"low"`.
9. Keep titles under 60 characters and put extra detail in `notes`.

## How the student uses the result

Save the JSON as a file such as `calculus-1.json`, then in College Pomodoro click **Import** at the bottom of the sidebar (or **Import a syllabus** on the start screen) and choose the file. The app creates the semester and course if needed, and puts exams and quizzes on the calendar as **Tests**, study weeks as **Week Study** bars across the week, and everything else as **Tasks**; subtasks appear as a checklist under their item. Importing the same file twice does not create duplicates, and re-importing an improved file adds the missing subtasks and dates to items that already exist.
