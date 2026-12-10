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
| `due` | no | The due or exam date as `"YYYY-MM-DD"`, with a four-digit year. Leave it out (do not guess) if the syllabus gives no date; the app files it under *Someday*. |
| `time` | no | 24-hour time `"HH:MM"` if the syllabus states one. |
| `pomodoros` | no | Estimated 25-minute focus sessions needed, a whole number from 1 to 5. See the guide below. |
| `priority` | no | `"high"`, `"medium"`, `"low"` or `"none"`. See the guide below. |
| `notes` | no | Useful details in one or two sentences: topics or chapters covered, weight in the grade, location, submission method, allowed materials. |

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

Save the JSON as a file such as `calculus-1.json`, then in College Pomodoro click **Import** at the bottom of the sidebar (or **Import a syllabus** on the start screen) and choose the file. The app creates the semester and course if needed, and puts exams and quizzes on the calendar as **Tests** and everything else as **Tasks**. Importing the same file twice does not create duplicates.
