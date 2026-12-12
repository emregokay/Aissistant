// Transcribed from docs/reference/Haftalik_Planlayici.xlsx: "Ayarlar" → Egzersiz Listesi (the catalog) and
// "Spor Programı" (the A/B/C full-body program: Full Body A/B/C). Start loads are blank in the sheet.
export const EXERCISE_CATALOG = [
  "Squat", "Goblet Squat", "Leg Press", "Romanian Deadlift", "Deadlift", "Hip Thrust", "Lunge", "Leg Extension",
  "Leg Curl", "Calf Raise", "Bench Press", "Incline Dumbbell Press", "Dumbbell Bench Press", "Chest Fly", "Push-up",
  "Dips", "Overhead Press", "Dumbbell Shoulder Press", "Lateral Raise", "Face Pull", "Lat Pulldown", "Pull-up",
  "Barbell Row", "Seated Cable Row", "Dumbbell Row", "Biceps Curl", "Hammer Curl", "Triceps Pushdown",
  "Overhead Triceps Extension", "Plank", "Cable Crunch", "Hanging Leg Raise", "Koşu Bandı", "Bisiklet", "Eliptik",
  "Kürek Makinesi",
] as const;

type Exercise = (typeof EXERCISE_CATALOG)[number];
export interface ProgramRow { day: "a" | "b" | "c"; exercise: Exercise; sets: number; repMin: number; repMax: number; restSec: number; note?: string }

export const PROGRAM: readonly ProgramRow[] = [
  { day: "a", exercise: "Squat", sets: 3, repMin: 6, repMax: 8, restSec: 120, note: "Diz parmak ucu yönünde, sırt dik" },
  { day: "a", exercise: "Bench Press", sets: 3, repMin: 6, repMax: 8, restSec: 120, note: "Kürek kemiklerini sık" },
  { day: "a", exercise: "Lat Pulldown", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "a", exercise: "Dumbbell Shoulder Press", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "a", exercise: "Plank", sets: 3, repMin: 30, repMax: 60, restSec: 60, note: "Tekrar yerine saniye yaz" },
  { day: "b", exercise: "Romanian Deadlift", sets: 3, repMin: 6, repMax: 8, restSec: 120, note: "Kalçayı geriye it, bel nötr" },
  { day: "b", exercise: "Incline Dumbbell Press", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "b", exercise: "Seated Cable Row", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "b", exercise: "Leg Press", sets: 3, repMin: 10, repMax: 12, restSec: 90 },
  { day: "b", exercise: "Biceps Curl", sets: 2, repMin: 10, repMax: 15, restSec: 60 },
  { day: "b", exercise: "Triceps Pushdown", sets: 2, repMin: 10, repMax: 15, restSec: 60 },
  { day: "c", exercise: "Goblet Squat", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "c", exercise: "Overhead Press", sets: 3, repMin: 6, repMax: 8, restSec: 120 },
  { day: "c", exercise: "Pull-up", sets: 3, repMin: 5, repMax: 8, restSec: 120, note: "Gerekirse asistli makine" },
  { day: "c", exercise: "Dumbbell Bench Press", sets: 3, repMin: 8, repMax: 12, restSec: 90 },
  { day: "c", exercise: "Leg Curl", sets: 3, repMin: 10, repMax: 12, restSec: 60 },
  { day: "c", exercise: "Lateral Raise", sets: 3, repMin: 12, repMax: 15, restSec: 60 },
  { day: "c", exercise: "Cable Crunch", sets: 3, repMin: 12, repMax: 15, restSec: 60 },
];
