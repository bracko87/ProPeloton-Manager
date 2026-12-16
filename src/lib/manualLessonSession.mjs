// Isolated manual lessons are a development-only, tab-scoped preview.
// They never overwrite the onboarding progress, history or prompt preference.
export const MANUAL_LESSON_STORAGE = 'ppm:manual-lesson-v1'
const AUTO = 'ppm:auto-start-tutorial'
const CHAIN = 'ppm:manual-tutorial-chain'
const PRACTICE = 'ppm:tutorial-race-practice-v1'

export function readManualLesson(storage) {
  try {
    const value = JSON.parse(storage.getItem(MANUAL_LESSON_STORAGE) ?? 'null')
    if (!value || typeof value.key !== 'string' ||
      typeof value.route !== 'string' || !/^\/dashboard\/[a-z0-9-]+(?:\/[a-z0-9-]+)*$/.test(value.route) ||
      typeof value.section !== 'string' || !/^[a-z0-9-]+$/.test(value.section) ||
      !Array.isArray(value.steps) || !value.steps.length || !value.steps.every(step => typeof step === 'string') ||
      !Number.isInteger(value.index) || value.index < 0 || value.index >= value.steps.length ||
      !Number.isInteger(value.revision) || value.revision < 0 || typeof value.startedAt !== 'string') return null
    return value
  } catch { return null }
}

export function beginManualLesson(storage, {key, route, section, steps}) {
  const lesson = {key, route, section, steps: [...steps], index: 0, revision: 0, startedAt: new Date().toISOString()}
  storage.setItem(MANUAL_LESSON_STORAGE, JSON.stringify(lesson))
  if (!readManualLesson(storage)) {
    storage.removeItem(MANUAL_LESSON_STORAGE)
    throw Error('Invalid manual lesson')
  }
  storage.removeItem(AUTO)
  storage.removeItem(CHAIN)
  storage.removeItem(PRACTICE)
  return lesson
}

export function manualLessonAllowsRoute(lesson, pathname, search = '') {
  return pathname === lesson.route ||
    (lesson.key === 'calendar' && pathname === '/dashboard/race-preparation' &&
      new URLSearchParams(search).get('tutorialPractice') === '1')
}

export function discardManualLesson(storage) {
  storage.removeItem(MANUAL_LESSON_STORAGE)
  storage.removeItem(PRACTICE)
}

export function clearManualLessonIfOutside(storage, pathname, search) {
  const lesson = readManualLesson(storage)
  if (lesson && !manualLessonAllowsRoute(lesson, pathname, search)) discardManualLesson(storage)
}

export function manualLessonProgress(lesson, key) {
  const selected = lesson.key === key
  return {
    tutorial_key: key,
    status: selected ? 'started' : 'skipped',
    last_step_key: selected ? lesson.steps[lesson.index] : null,
    started_at: selected ? lesson.startedAt : null,
    completed_at: null,
    skipped_at: null,
  }
}

export function saveManualLessonStep(storage, key, status, stepKey) {
  const lesson = readManualLesson(storage)
  if (!lesson) return null
  if (lesson.key === key && status === 'started') {
    const index = stepKey == null ? 0 : lesson.steps.indexOf(stepKey)
    if (index >= 0) {
      lesson.index = index
      storage.setItem(MANUAL_LESSON_STORAGE, JSON.stringify(lesson))
    }
  }
  // Closing and completion are handled by the overlay; do not mutate saved
  // onboarding state even when a page's own handler tries to skip other lessons.
  return manualLessonProgress(lesson,key)
}

export function manualLessonIsLast(lesson, label) {
  const match = /^\s*(\d+)\s*\/\s*(\d+)\s*$/.exec(label ?? '')
  return Boolean(match && +match[1] === +match[2] && +match[2] === lesson.steps.length && lesson.index === lesson.steps.length - 1)
}

export function previousManualLessonStep(storage) {
  const lesson = readManualLesson(storage)
  if (!lesson || lesson.index === 0) return null
  lesson.index--
  lesson.revision++
  storage.setItem(MANUAL_LESSON_STORAGE, JSON.stringify(lesson))
  return lesson.route + '?manualLessonRevision=' + lesson.revision
}

export function endManualLesson(storage) {
  const lesson = readManualLesson(storage)
  if (!lesson) return null
  discardManualLesson(storage)
  storage.removeItem(AUTO)
  storage.removeItem(CHAIN)
  return '/dashboard/manual?section=' + encodeURIComponent(lesson.section)
}

const labels = {
  en: ['Finish lesson', 'Return to manual'],
  'sr-Latn': ['Završi lekciju', 'Nazad na priručnik'],
  de: ['Lektion abschließen', 'Zurück zum Handbuch'],
  hr: ['Završi lekciju', 'Povratak na priručnik'],
  es: ['Finalizar lección', 'Volver al manual'],
  it: ['Completa lezione', 'Torna al manuale'],
  fr: ['Terminer la leçon', 'Retour au manuel'],
  ru: ['Завершить урок', 'Вернуться к руководству'],
}
export function manualLessonLabels(language) {
  const lower = String(language ?? 'en').toLowerCase()
  const key = lower.startsWith('sr') ? 'sr-Latn' : lower.split('-')[0]
  const [finish, back] = labels[key] ?? labels.en
  return {finish,back}
}
