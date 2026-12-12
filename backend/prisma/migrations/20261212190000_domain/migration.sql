-- CreateEnum
CREATE TYPE "Category" AS ENUM ('work', 'course', 'gym', 'personal', 'rest');

-- CreateEnum
CREATE TYPE "TimeBlockStatus" AS ENUM ('planned', 'done_as_planned', 'done_other', 'skipped');

-- CreateEnum
CREATE TYPE "TaskStatus" AS ENUM ('todo', 'in_progress', 'waiting', 'done');

-- CreateEnum
CREATE TYPE "Priority" AS ENUM ('high', 'medium', 'low');

-- CreateEnum
CREATE TYPE "Area" AS ENUM ('work', 'course', 'gym', 'nutrition', 'personal', 'meeting', 'idea');

-- CreateEnum
CREATE TYPE "ProjectStatus" AS ENUM ('active', 'on_hold', 'idea', 'done');

-- CreateEnum
CREATE TYPE "WorkoutDay" AS ENUM ('a', 'b', 'c', 'cardio', 'other');

-- CreateEnum
CREATE TYPE "Mark" AS ENUM ('done', 'in_progress', 'missed');

-- CreateEnum
CREATE TYPE "Mood" AS ENUM ('great', 'good', 'normal', 'bad', 'awful');

-- CreateEnum
CREATE TYPE "NutritionRating" AS ENUM ('very_good', 'good', 'fair', 'poor');

-- CreateEnum
CREATE TYPE "MealType" AS ENUM ('breakfast', 'snack', 'lunch', 'pre_workout', 'post_workout', 'dinner', 'night');

-- CreateEnum
CREATE TYPE "CourseDeadlineKind" AS ENUM ('midterm', 'final', 'quiz', 'assignment', 'project', 'presentation', 'other');

-- CreateEnum
CREATE TYPE "CourseDeadlineStatus" AS ENUM ('pending', 'preparing', 'completed');

-- CreateEnum
CREATE TYPE "CourseTopicStatus" AS ENUM ('not_started', 'studying', 'done', 'needs_review');

-- CreateEnum
CREATE TYPE "NoteAction" AS ENUM ('required', 'task_created', 'none');

-- CreateTable
CREATE TABLE "UserSettings" (
    "userId" UUID NOT NULL,
    "gymDaysPerWeek" INTEGER NOT NULL DEFAULT 3,
    "proteinTargetG" INTEGER NOT NULL DEFAULT 140,
    "kcalTarget" INTEGER NOT NULL DEFAULT 2400,
    "waterTargetLiters" DECIMAL(4,2) NOT NULL DEFAULT 2.5,
    "sleepTargetHours" DECIMAL(4,2) NOT NULL DEFAULT 7.5,
    "loadStepKg" DECIMAL(5,2) NOT NULL DEFAULT 2.5,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "UserSettings_pkey" PRIMARY KEY ("userId")
);

-- CreateTable
CREATE TABLE "SyncCounter" (
    "userId" UUID NOT NULL,
    "seq" BIGINT NOT NULL DEFAULT 0,

    CONSTRAINT "SyncCounter_pkey" PRIMARY KEY ("userId")
);

-- CreateTable
CREATE TABLE "Week" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "startDate" DATE NOT NULL,
    "focus" TEXT,
    "reviewGood" TEXT,
    "reviewHard" TEXT,
    "reviewChange" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Week_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "TimeBlock" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "start" TEXT NOT NULL,
    "end" TEXT NOT NULL,
    "category" "Category" NOT NULL,
    "title" TEXT NOT NULL,
    "doneTitle" TEXT,
    "projectId" UUID,
    "status" "TimeBlockStatus" NOT NULL DEFAULT 'planned',
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "TimeBlock_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "DailyCheckIn" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "sleepHours" DECIMAL(4,2),
    "waterLiters" DECIMAL(4,2),
    "energy" INTEGER,
    "mood" "Mood",
    "nutritionRating" "NutritionRating",
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "DailyCheckIn_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "WeeklyGoal" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "weekId" UUID NOT NULL,
    "position" INTEGER NOT NULL DEFAULT 0,
    "text" TEXT NOT NULL,
    "mark" "Mark",
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "WeeklyGoal_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Task" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "title" TEXT NOT NULL,
    "area" "Area" NOT NULL,
    "projectId" UUID,
    "priority" "Priority" NOT NULL DEFAULT 'medium',
    "dueDate" DATE,
    "status" "TaskStatus" NOT NULL DEFAULT 'todo',
    "completedAt" TIMESTAMP(3),
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Task_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Project" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "description" TEXT,
    "people" TEXT,
    "status" "ProjectStatus" NOT NULL DEFAULT 'active',
    "startDate" DATE,
    "targetDate" DATE,
    "nextStep" TEXT,
    "notes" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Project_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "CourseDeadline" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "kind" "CourseDeadlineKind" NOT NULL,
    "title" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "weightPct" DECIMAL(5,2),
    "status" "CourseDeadlineStatus" NOT NULL DEFAULT 'pending',
    "score" DECIMAL(5,2),
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "CourseDeadline_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "CourseTopic" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "position" INTEGER NOT NULL DEFAULT 0,
    "topic" TEXT NOT NULL,
    "source" TEXT,
    "plannedDate" DATE,
    "status" "CourseTopicStatus" NOT NULL DEFAULT 'not_started',
    "understanding" INTEGER,
    "studyHours" DECIMAL(6,2),
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "CourseTopic_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Exercise" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Exercise_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ProgramItem" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "day" "WorkoutDay" NOT NULL,
    "position" INTEGER NOT NULL DEFAULT 0,
    "exerciseId" UUID NOT NULL,
    "sets" INTEGER NOT NULL,
    "repMin" INTEGER NOT NULL,
    "repMax" INTEGER NOT NULL,
    "startLoadKg" DECIMAL(6,2),
    "restSec" INTEGER,
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "ProgramItem_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "WorkoutSet" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "day" "WorkoutDay" NOT NULL,
    "exerciseId" UUID NOT NULL,
    "sets" INTEGER NOT NULL,
    "reps" INTEGER NOT NULL,
    "loadKg" DECIMAL(6,2),
    "durationMin" INTEGER,
    "rpe" INTEGER,
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "WorkoutSet_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Meal" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "meal" "MealType" NOT NULL,
    "text" TEXT NOT NULL,
    "proteinG" DECIMAL(6,1),
    "kcal" INTEGER,
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Meal_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "BodyMeasurement" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "weightKg" DECIMAL(5,2),
    "waistCm" DECIMAL(5,1),
    "fatPct" DECIMAL(4,1),
    "note" TEXT,
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "BodyMeasurement_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Note" (
    "id" UUID NOT NULL,
    "userId" UUID NOT NULL,
    "date" DATE NOT NULL,
    "area" "Area" NOT NULL,
    "projectId" UUID,
    "title" TEXT NOT NULL,
    "body" TEXT,
    "action" "NoteAction",
    "tags" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "version" INTEGER NOT NULL DEFAULT 1,
    "changeSeq" BIGINT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "Note_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "Week_userId_changeSeq_key" ON "Week"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "TimeBlock_userId_changeSeq_key" ON "TimeBlock"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "DailyCheckIn_userId_changeSeq_key" ON "DailyCheckIn"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "WeeklyGoal_userId_changeSeq_key" ON "WeeklyGoal"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "Task_userId_changeSeq_key" ON "Task"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "Project_userId_changeSeq_key" ON "Project"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "CourseDeadline_userId_changeSeq_key" ON "CourseDeadline"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "CourseTopic_userId_changeSeq_key" ON "CourseTopic"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "Exercise_userId_changeSeq_key" ON "Exercise"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "ProgramItem_userId_changeSeq_key" ON "ProgramItem"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "WorkoutSet_userId_changeSeq_key" ON "WorkoutSet"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "Meal_userId_changeSeq_key" ON "Meal"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "BodyMeasurement_userId_changeSeq_key" ON "BodyMeasurement"("userId", "changeSeq");

-- CreateIndex
CREATE UNIQUE INDEX "Note_userId_changeSeq_key" ON "Note"("userId", "changeSeq");

-- AddForeignKey
ALTER TABLE "UserSettings" ADD CONSTRAINT "UserSettings_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "SyncCounter" ADD CONSTRAINT "SyncCounter_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Week" ADD CONSTRAINT "Week_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "TimeBlock" ADD CONSTRAINT "TimeBlock_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DailyCheckIn" ADD CONSTRAINT "DailyCheckIn_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "WeeklyGoal" ADD CONSTRAINT "WeeklyGoal_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Task" ADD CONSTRAINT "Task_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Project" ADD CONSTRAINT "Project_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CourseDeadline" ADD CONSTRAINT "CourseDeadline_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CourseTopic" ADD CONSTRAINT "CourseTopic_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Exercise" ADD CONSTRAINT "Exercise_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ProgramItem" ADD CONSTRAINT "ProgramItem_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "WorkoutSet" ADD CONSTRAINT "WorkoutSet_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Meal" ADD CONSTRAINT "Meal_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "BodyMeasurement" ADD CONSTRAINT "BodyMeasurement_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Note" ADD CONSTRAINT "Note_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

