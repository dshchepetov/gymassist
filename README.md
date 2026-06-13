# Gymassist

Gymassist is a SwiftUI iOS workout tracker MVP focused on planned workouts, active set execution, rest timers, comments, history, and progress statistics.

## Requirements

- Xcode 15 or newer
- iOS 17 or newer

## Current MVP

- Workout templates with exercises and per-set planned weight, reps, warm-up flag, and rest override.
- Workout templates show planned set count, work volume, and estimated duration.
- Built-in exercise catalog for quicker template creation.
- Template duplication and workout start with previous actual results.
- Quick workout start without creating a template first.
- Completed quick workouts can be saved as reusable templates.
- Scheduled workouts with planned date/time, weekly repeat, notes, local reminders, quick start, edit, delete, and manual completion.
- Home resume card for unfinished workouts and 7-day activity summary.
- Default rest between sets and rest between exercises.
- Active workout mode with editable actual weight/reps, set completion, rest timer, pause/resume, skip/extend controls, sound, haptic feedback, and local notifications.
- Workout session title can be edited during the workout, on the finished screen, and later from history.
- Rest timer state, including paused remaining time, is persisted on the active workout session and restored when the workout screen is reopened.
- Scheduled workout reminder settings with enable/disable and configurable lead time.
- In-workout adjustment for today's exercise name, exercise structure, rest duration, warm-up flag, extra sets, added exercises, and mistaken set completion.
- Completed workouts can update the source template so actual results become the next planned weights/reps.
- Previous-result comparison while logging the current set.
- Optional RPE/RIR and estimated one-rep max tracking for performed sets.
- Workout and set comments.
- Workout history with plan vs actual values.
- History search and calendar day view with daily volume/set summary and scheduled workouts.
- Exercise statistics with 30-day, 90-day, and all-time periods, weekly volume chart, muscle-group load distribution, records, month-ago comparison, last/previous volume, best weight, best reps, estimated one-rep max, per-set history, and Charts-based progress graph.
- Exercise goals with target weight/reps, optional target date, progress percentage, archive/restore, and completion actions.
- History highlights personal-record sets.
- Body measurements tab with body weight, waist, chest, hips, notes, last-measurement summary, and weight progress chart.
- CSV exports from Settings for workouts, body measurements, scheduled workouts, and exercise goals.
- Workout CSV includes RPE/RIR, estimated one-rep max, and personal-record flags.
- Structured JSON backup export and import with UUID-based merge for templates, workout sessions, scheduled workouts, exercise goals, and body measurements.

## Run

Open `Gymassist.xcodeproj` in Xcode, choose the `Gymassist` scheme, and run on an iOS 17+ simulator or device.
