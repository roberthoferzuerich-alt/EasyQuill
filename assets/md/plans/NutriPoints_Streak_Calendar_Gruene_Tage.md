# Implementation Plan - Streak Calendar Screen ("Grüne Tage")

Create a new Calendar / History Screen ("Grüne Tage") matching the design and layout of the provided reference video and link it to the top-right bag/briefcase icon (`Icons.business_center_rounded`) in `HeuteScreen`.

## User Review Required

> [!NOTE]
> The new screen includes an interactive month/year calendar grid with checkmark badges for "Grüne Tage", selected date indicator, activity statistics (`Aktiv`, `Grüne Tage`, `Gewicht`), and a share success button (`Teile deinen Erfolg`).

## Proposed Changes

### Presentation / Heute Screen

#### [NEW] [streak_calendar_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/yazio/lib/presentation/heute/streak_calendar_screen.dart)
- Create `StreakCalendarScreen` widget.
- Header AppBar: Close (`X`) button, selected date formatted (e.g. `23. August 2026`), calendar action icon.
- Month Selector: Month name and year (e.g., `August 2026`) with `<` and `>` navigation arrows.
- Calendar Grid:
  - Weekday labels (`M D M D F S S`).
  - Monthly day cells with selection highlight (blue filled circle) and green checkmark badges for completed days ("Grüne Tage").
- Summary Statistics Row:
  - Trophy icon: **Aktiv** (e.g., `2 Tage`).
  - Verified badge icon: **Grüne Tage** (e.g., `1 / 31`).
  - Scale icon: **Gewicht** (e.g., `+/-0.0 kg`).
- Success Action Card:
  - Share icon and button label: **Teile deinen Erfolg**.

#### [MODIFY] [heute_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/yazio/lib/presentation/heute/heute_screen.dart)
- Import `streak_calendar_screen.dart`.
- Update top-right bag icon (`IconButton(icon: Icon(Icons.business_center_rounded)...)`) `onPressed` callback to navigate to `StreakCalendarScreen`.

## Verification Plan

### Automated Tests
- Run `flutter analyze` to ensure clean code without warnings or errors.

### Manual Verification
- Tap top-right bag icon on the Heute screen to open the new Calendar screen.
- Verify month navigation (`<` and `>`), date selection, badges, summary statistics row, and share button.
