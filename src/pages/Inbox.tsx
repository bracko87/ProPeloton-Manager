'use client'

/**
 * Inbox.tsx
 * Real inbox page connected to Supabase RPCs.
 * Uses the app's shared Supabase client.
 */

import React from 'react'
import { useTranslation } from 'react-i18next'
// KEEP THE SAME WORKING IMPORT PATH YOU ALREADY USE:
import { supabase } from '@/lib/supabase'

type Thread = {
  conversation_id: string
  conversation_type: 'direct' | 'admin_direct'
  subject: string | null
  display_name: string
  other_user_id: string | null
  last_message_preview: string | null
  last_message_at: string
  unread_count: number
  can_reply: boolean
}

type InboxMessage = {
  id: string
  conversation_id: string
  sender_user_id: string | null
  sender_kind: 'user' | 'admin' | 'system'
  sender_display_name: string
  body: string
  created_at: string
}

type BugResolutionFeedback = {
  delivery_id: string
  message_id: string | null
  page_label: string
  response: 'fixed' | 'persists' | null
  response_body: string | null
  responded_at: string | null
  can_respond: boolean
}

function ResolutionFeedback({ item, onChanged }: { item: BugResolutionFeedback; onChanged: () => Promise<void> }) {
  const { t } = useTranslation('accountPages')
  const [expanded, setExpanded] = React.useState(false)
  const [body, setBody] = React.useState('')
  const [busy, setBusy] = React.useState(false)
  const [error, setError] = React.useState<string | null>(null)
  const [submitted, setSubmitted] = React.useState<'fixed' | 'persists' | null>(null)
  async function respond(response: 'fixed' | 'persists') {
    if (busy || submitted || item.response || !item.can_respond || (response === 'persists' && !body.trim())) return
    setBusy(true)
    setError(null)
    try {
      const { error: rpcError } = await supabase.rpc('inbox_respond_bug_resolution_v1', {
        p_delivery_id: item.delivery_id, p_response: response, p_body: response === 'persists' ? body.trim() : null,
      })
      if (rpcError) throw rpcError
      setSubmitted(response)
      await onChanged()
    } catch (err) {
      setError((err as { message?: string })?.message || t('inbox.bugFeedbackFailed', { defaultValue: 'Could not submit feedback. Please try again.' }))
    } finally { setBusy(false) }
  }
  const response = item.response || submitted
  return (
    <div className="mt-3 space-y-3 rounded-xl border border-slate-300 bg-white p-3 text-sm text-slate-900">
      <div className="font-semibold">{t('inbox.bugFeedbackTitle', { defaultValue: 'Bug report: {{page}}', page: item.page_label })}</div>
      {response ? (
        <div role="status" className="space-y-2">
          <div className="font-medium">{response === 'fixed' ? t('inbox.bugFixedConfirmed', { defaultValue: 'Fix confirmed. Thank you!' }) : t('inbox.bugReopened', { defaultValue: 'Your report has been reopened. The administrator has received your feedback.' })}</div>
          {response === 'persists' && (item.response_body || body) ? <div className="whitespace-pre-wrap break-words rounded-lg bg-slate-100 p-2">{item.response_body || body}</div> : null}
        </div>
      ) : !item.can_respond ? (
        <div>{t('inbox.bugFeedbackUnavailable', { defaultValue: 'This resolution is not currently awaiting feedback.' })}</div>
      ) : (
        <>
          <div>{t('inbox.bugFeedbackQuestion', { defaultValue: 'Has the reported issue been fixed?' })}</div>
          <div className="flex flex-wrap gap-2">
            <button type="button" disabled={busy || expanded} onClick={() => void respond('fixed')} className="rounded-lg border border-emerald-500 px-3 py-2 font-medium text-emerald-800 disabled:opacity-50">{t('inbox.bugIssueFixed', { defaultValue: 'Issue fixed' })}</button>
            <button type="button" disabled={busy} onClick={() => setExpanded(!expanded)} className="rounded-lg border border-amber-500 px-3 py-2 font-medium text-amber-900 disabled:opacity-50">{t('inbox.bugIssuePersists', { defaultValue: 'Issue still exists' })}</button>
          </div>
          {expanded ? (
            <div className="space-y-2">
              <textarea aria-label={t('inbox.bugFeedbackDescribe', { defaultValue: 'Describe what is still not working' })} placeholder={t('inbox.bugFeedbackDescribe', { defaultValue: 'Describe what is still not working' })} maxLength={4000} rows={4} value={body} onChange={e => setBody(e.target.value)} disabled={busy} className="w-full rounded-lg border border-slate-300 p-2"/>
              <button type="button" disabled={busy || !body.trim()} onClick={() => void respond('persists')} className="rounded-lg bg-slate-900 px-3 py-2 font-medium text-white disabled:opacity-50">{busy ? t('inbox.sending') : t('inbox.bugFeedbackSend', { defaultValue: 'Send reply and reopen report' })}</button>
            </div>
          ) : null}
        </>
      )}
      {error ? <div role="alert" className="text-red-700">{error}</div> : null}
    </div>
  )
}

type ComposeTarget = {
  userId: string
  displayName: string
  clubName?: string
}

function formatDateTime(value: string | null | undefined, locale: string): string {
  if (!value) return ''

  const d = new Date(value)

  if (Number.isNaN(d.getTime())) {
    return ''
  }

  return new Intl.DateTimeFormat(locale, {
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  }).format(d)
}

function getInitials(name: string): string {
  return (
    name
      .split(' ')
      .slice(0, 2)
      .map(part => part[0]?.toUpperCase() ?? '')
      .join('') || '?'
  )
}

export default function InboxPage(): JSX.Element {
  const { t, i18n } = useTranslation('accountPages')
  const locale = i18n.resolvedLanguage ?? i18n.language

  const [currentUserId, setCurrentUserId] = React.useState<string | null>(null)
  const [authChecked, setAuthChecked] = React.useState(false)

  const [threads, setThreads] = React.useState<Thread[]>([])
  const [activeThreadId, setActiveThreadId] = React.useState<string | null>(null)
  const [messages, setMessages] = React.useState<InboxMessage[]>([])
  const [bugFeedback, setBugFeedback] = React.useState<BugResolutionFeedback[]>([])
  const [feedbackError, setFeedbackError] = React.useState<string | null>(null)
  const feedbackRequest = React.useRef(0)
  const loadBugFeedback = React.useCallback(async (conversationId: string) => {
    const request = ++feedbackRequest.current
    setFeedbackError(null)
    const { data, error: rpcError } = await supabase.rpc('inbox_bug_resolution_feedback_v1', { p_conversation_id: conversationId })
    if (request !== feedbackRequest.current) return
    if (rpcError) {
      setBugFeedback([])
      setFeedbackError(rpcError.message)
    } else {
      setBugFeedback((data ?? []) as BugResolutionFeedback[])
    }
  }, [])
  React.useEffect(() => {
    ++feedbackRequest.current
    setBugFeedback([])
    setFeedbackError(null)
    if (activeThreadId) void loadBugFeedback(activeThreadId)
    return () => { ++feedbackRequest.current }
  }, [activeThreadId, loadBugFeedback])

  const [search, setSearch] = React.useState('')
  const [draft, setDraft] = React.useState('')
  const [composeTarget, setComposeTarget] = React.useState<ComposeTarget | null>(null)

  const [loadingThreads, setLoadingThreads] = React.useState(true)
  const [loadingMessages, setLoadingMessages] = React.useState(false)
  const [sending, setSending] = React.useState(false)
  const [error, setError] = React.useState<string | null>(null)

  const activeThread = React.useMemo(
    () => threads.find(thread => thread.conversation_id === activeThreadId) ?? null,
    [threads, activeThreadId]
  )

  const filteredThreads = React.useMemo(() => {
    const q = search.trim().toLowerCase()

    if (!q) return threads

    return threads.filter(thread => {
      return (
        thread.display_name.toLowerCase().includes(q) ||
        (thread.subject ?? '').toLowerCase().includes(q) ||
        (thread.last_message_preview ?? '').toLowerCase().includes(q)
      )
    })
  }, [threads, search])

  const unreadMessagesCount = React.useMemo(
    () => threads.reduce((sum, thread) => sum + Math.max(thread.unread_count || 0, 0), 0),
    [threads]
  )

  const unreadConversationsCount = React.useMemo(
    () => threads.filter(thread => (thread.unread_count || 0) > 0).length,
    [threads]
  )

  const readConversationsCount = React.useMemo(
    () => Math.max(threads.length - unreadConversationsCount, 0),
    [threads, unreadConversationsCount]
  )

  const loadThreads = React.useCallback(async () => {
    setLoadingThreads(true)
    setError(null)

    try {
      const { data, error: rpcError } = await supabase.rpc('inbox_list_threads')

      if (rpcError) {
        setError(rpcError.message)
        setThreads([])
        setActiveThreadId(null)
        return []
      }

      const nextThreads = (data ?? []) as Thread[]
      setThreads(nextThreads)

      setActiveThreadId(current => {
        if (current && nextThreads.some(thread => thread.conversation_id === current)) {
          return current
        }

        if (composeTarget) {
          return null
        }

        return nextThreads[0]?.conversation_id ?? null
      })

      return nextThreads
    } catch (err) {
      setError(err instanceof Error ? err.message : t('inbox.loadConversationsFailed'))
      setThreads([])
      setActiveThreadId(null)
      return []
    } finally {
      setLoadingThreads(false)
    }
  }, [composeTarget, t])

  const loadMessages = React.useCallback(async (conversationId: string) => {
    setLoadingMessages(true)
    setError(null)

    try {
      const { data, error: rpcError } = await supabase.rpc('inbox_get_messages', {
        p_conversation_id: conversationId
      })

      if (rpcError) {
        setError(rpcError.message)
        setMessages([])
        return
      }

      setMessages((data ?? []) as InboxMessage[])

      await supabase.rpc('inbox_mark_conversation_read', {
        p_conversation_id: conversationId
      })

      setThreads(current =>
        current.map(thread =>
          thread.conversation_id === conversationId
            ? { ...thread, unread_count: 0 }
            : thread
        )
      )
    } catch (err) {
      setError(err instanceof Error ? err.message : t('inbox.loadMessagesFailed'))
      setMessages([])
    } finally {
      setLoadingMessages(false)
    }
  }, [t])

  React.useEffect(() => {
    const raw = sessionStorage.getItem('inbox_compose_target')
    if (!raw) return

    try {
      const parsed = JSON.parse(raw)
      setComposeTarget(parsed)
    } catch (error) {
      console.error('Failed to parse compose target:', error)
    } finally {
      sessionStorage.removeItem('inbox_compose_target')
    }
  }, [])

  React.useEffect(() => {
    let mounted = true

    void (async () => {
      try {
        const {
          data: { user },
          error: userError
        } = await supabase.auth.getUser()

        if (!mounted) return

        if (userError || !user) {
          setCurrentUserId(null)
          setError(t('inbox.signInRequired'))
          setLoadingThreads(false)
          setAuthChecked(true)
          return
        }

        setCurrentUserId(user.id)
        setAuthChecked(true)
        await loadThreads()
      } catch (err) {
        if (!mounted) return
        setCurrentUserId(null)
        setError(err instanceof Error ? err.message : t('inbox.initializeFailed'))
        setLoadingThreads(false)
        setAuthChecked(true)
      }
    })()

    return () => {
      mounted = false
    }
  }, [loadThreads, t])

  React.useEffect(() => {
    if (!composeTarget) {
      return
    }

    if (loadingThreads) {
      return
    }

    const existingDirect = threads.find(
      thread =>
        thread.conversation_type === 'direct' &&
        thread.other_user_id === composeTarget.userId
    )

    if (existingDirect) {
      setComposeTarget(null)
      setActiveThreadId(existingDirect.conversation_id)
      return
    }

    setActiveThreadId(null)
    setMessages([])
  }, [composeTarget, threads, loadingThreads])

  React.useEffect(() => {
    if (!activeThreadId) {
      setMessages([])
      return
    }

    void loadMessages(activeThreadId)
  }, [activeThreadId, loadMessages])

  function handleSelectThread(threadId: string) {
    if (composeTarget) {
      setComposeTarget(null)
    }

    setActiveThreadId(threadId)
  }

  async function handleRefresh() {
    await loadThreads()
    if (activeThreadId) {
      await loadMessages(activeThreadId)
      await loadBugFeedback(activeThreadId)
    }
  }

  async function handleSendMessage(e: React.FormEvent) {
    e.preventDefault()

    const body = draft.trim()

    if (!body || sending) {
      return
    }

    setSending(true)
    setError(null)

    try {
      if (activeThread?.conversation_id) {
        if (!activeThread.can_reply) {
          return
        }

        const { error: rpcError } = await supabase.rpc('inbox_send_message', {
          p_conversation_id: activeThread.conversation_id,
          p_body: body
        })

        if (rpcError) {
          setError(rpcError.message)
          return
        }

        setDraft('')
        await loadMessages(activeThread.conversation_id)
        await loadThreads()
        return
      }

      if (!composeTarget) {
        return
      }

      const { error: rpcError } = await supabase.rpc('inbox_start_direct_conversation', {
        p_other_user_id: composeTarget.userId,
        p_body: body,
        p_subject: null
      })

      if (rpcError) {
        console.error('Failed to start conversation:', rpcError)
        setError(rpcError.message)
        return
      }

      const targetUserId = composeTarget.userId

      setDraft('')
      setComposeTarget(null)

      const updatedThreads = await loadThreads()
      const createdThread = updatedThreads.find(
        thread =>
          thread.conversation_type === 'direct' &&
          thread.other_user_id === targetUserId
      )

      if (createdThread) {
        setActiveThreadId(createdThread.conversation_id)
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : t('inbox.sendFailed'))
    } finally {
      setSending(false)
    }
  }

  const composerPlaceholder = composeTarget
    ? t('inbox.writeTo', { name: composeTarget.displayName })
    : t('inbox.write')

  return (
    <div className="w-full">
      <div className="mb-5 flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-slate-900">{t('inbox.title')}</h1>
          <p className="mt-1 text-sm text-slate-500">
            {t('inbox.subtitle')}
          </p>
        </div>

        <button
          type="button"
          onClick={() => void handleRefresh()}
          className="inline-flex items-center rounded-xl border border-slate-300 bg-white px-4 py-2 text-sm font-medium text-slate-700 shadow-sm transition hover:bg-slate-50"
        >
          {t('inbox.refresh')}
        </button>
      </div>

      <div className="mb-4 grid gap-3 md:grid-cols-3">
        <div className="rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-sm">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-slate-400">
            {t('inbox.unreadMessages')}
          </div>
          <div className="mt-1 text-sm font-medium text-slate-900">{unreadMessagesCount}</div>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-sm">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-slate-400">
            {t('inbox.conversations')}
          </div>
          <div className="mt-1 text-sm font-medium text-slate-900">{threads.length}</div>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-sm">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-slate-400">
            {t('inbox.readConversations')}
          </div>
          <div className="mt-1 text-sm font-medium text-slate-900">{readConversationsCount}</div>
        </div>
      </div>

      {error ? (
        <div className="mb-4 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-700">
          {error}
        </div>
      ) : null}

      {!authChecked ? null : (
        <div className="grid min-h-[calc(100vh-180px)] grid-cols-1 overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-sm lg:grid-cols-[340px_1fr]">
          <aside className="border-r border-slate-200 bg-slate-50/80">
            <div className="border-b border-slate-200 p-4">
              <input
                type="text"
                value={search}
                onChange={e => setSearch(e.target.value)}
                placeholder={t('inbox.search')}
                className="w-full rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 outline-none placeholder:text-slate-400 focus:border-slate-400"
              />
            </div>

            <div className="max-h-[calc(100vh-260px)] overflow-y-auto">
              {loadingThreads ? (
                <div className="p-5 text-sm text-slate-500">{t('inbox.loadingConversations')}</div>
              ) : filteredThreads.length === 0 ? (
                <div className="p-5 text-sm text-slate-500">
                  {!currentUserId
                    ? t('inbox.noAuth')
                    : search.trim()
                      ? t('inbox.noFound')
                      : t('inbox.noAccount')}
                </div>
              ) : (
                filteredThreads.map(thread => {
                  const isActive = thread.conversation_id === activeThreadId

                  return (
                    <button
                      key={thread.conversation_id}
                      onClick={() => handleSelectThread(thread.conversation_id)}
                      className={`w-full border-b border-slate-200 px-4 py-4 text-left transition ${
                        isActive ? 'bg-white' : 'hover:bg-white/70'
                      }`}
                    >
                      <div className="flex items-start gap-3">
                        <div
                          className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-xs font-semibold ${
                            thread.conversation_type === 'admin_direct'
                              ? 'bg-amber-100 text-amber-700'
                              : 'bg-slate-200 text-slate-700'
                          }`}
                        >
                          {thread.conversation_type === 'admin_direct'
                            ? 'AD'
                            : getInitials(thread.display_name)}
                        </div>

                        <div className="min-w-0 flex-1">
                          <div className="flex items-center justify-between gap-2">
                            <div className="truncate text-sm font-semibold text-slate-900">
                              {thread.display_name}
                            </div>
                            <div className="shrink-0 text-[11px] text-slate-400">
                              {formatDateTime(thread.last_message_at, locale)}
                            </div>
                          </div>

                          {thread.subject ? (
                            <div className="mt-0.5 truncate text-xs font-medium text-slate-600">
                              {thread.subject}
                            </div>
                          ) : null}

                          <div className="mt-1 truncate text-sm text-slate-500">
                            {thread.last_message_preview ?? t('inbox.noMessagesYet')}
                          </div>
                        </div>

                        {thread.unread_count > 0 ? (
                          <div className="ml-2 flex h-6 min-w-6 items-center justify-center rounded-full bg-slate-900 px-2 text-[11px] font-semibold text-white">
                            {thread.unread_count}
                          </div>
                        ) : null}
                      </div>
                    </button>
                  )
                })
              )}
            </div>
          </aside>

          <section className="flex min-h-[calc(100vh-180px)] flex-col">
            {!activeThread && !composeTarget ? (
              <div className="flex flex-1 items-center justify-center p-8 text-center">
                <div>
                  <div className="text-base font-medium text-slate-900">
                    {t('inbox.noneSelected')}
                  </div>
                  <div className="mt-1 text-sm text-slate-500">
                    {threads.length > 0
                      ? t('inbox.chooseThread')
                      : t('inbox.openHere')}
                  </div>
                </div>
              </div>
            ) : (
              <>
                <header className="flex items-center justify-between border-b border-slate-200 px-5 py-4">
                  {activeThread ? (
                    <>
                      <div className="flex items-center gap-3">
                        <div
                          className={`flex h-12 w-12 items-center justify-center rounded-full text-sm font-semibold ${
                            activeThread.conversation_type === 'admin_direct'
                              ? 'bg-amber-100 text-amber-700'
                              : 'bg-slate-200 text-slate-700'
                          }`}
                        >
                          {activeThread.conversation_type === 'admin_direct'
                            ? 'AD'
                            : getInitials(activeThread.display_name)}
                        </div>

                        <div>
                          <div className="font-semibold text-slate-900">
                            {activeThread.display_name}
                          </div>
                          <div className="text-xs text-slate-500">
                            {activeThread.subject ||
                              (activeThread.can_reply
                                ? t('inbox.directConversation')
                                : t('inbox.adminThread'))}
                          </div>
                        </div>
                      </div>

                      <div className="text-xs text-slate-400">
                        {activeThread.can_reply ? t('inbox.repliesEnabled') : t('inbox.readOnly')}
                      </div>
                    </>
                  ) : composeTarget ? (
                    <>
                      <div className="flex items-center gap-3">
                        <div className="flex h-12 w-12 items-center justify-center rounded-full bg-slate-200 text-sm font-semibold text-slate-700">
                          {getInitials(composeTarget.displayName)}
                        </div>

                        <div>
                          <div className="font-semibold text-slate-900">
                            {composeTarget.displayName}
                          </div>
                          <div className="text-xs text-slate-500">
                            {composeTarget.clubName
                              ? t('inbox.newDirectTeam', { team: composeTarget.clubName })
                              : t('inbox.newDirect')}
                          </div>
                        </div>
                      </div>

                      <div className="text-xs text-slate-400">{t('inbox.newConversation')}</div>
                    </>
                  ) : null}
                </header>

                <div className="flex-1 space-y-4 overflow-y-auto bg-white px-5 py-5">
                  {feedbackError && activeThread?.conversation_type === 'admin_direct' ? <div role="alert" className="text-sm text-red-700">{t('inbox.bugFeedbackFailed', { defaultValue: 'Could not load bug feedback. Please refresh.' })}</div> : null}
                  {composeTarget && !activeThread ? (
                    <div className="rounded-2xl border border-dashed border-slate-300 p-6">
                      <div className="text-sm font-medium text-slate-900">{t('inbox.newConversation')}</div>
                      <div className="mt-1 text-sm text-slate-500">
                        {t('inbox.firstMessage')}{' '}
                        <span className="font-medium text-slate-700">
                          {composeTarget.displayName}
                        </span>
                        {composeTarget.clubName
                          ? ` ${t('inbox.fromTeam', { team: composeTarget.clubName })}`
                          : '.'}
                      </div>
                    </div>
                  ) : loadingMessages ? (
                    <div className="text-sm text-slate-500">{t('inbox.loadingMessages')}</div>
                  ) : messages.length === 0 ? (
                    <div className="rounded-2xl border border-dashed border-slate-300 p-6 text-sm text-slate-500">
                      {t('inbox.noMessages')}
                    </div>
                  ) : (
                    messages.map(message => {
                      const isMine =
                        message.sender_kind === 'user' &&
                        !!currentUserId &&
                        message.sender_user_id === currentUserId

                      const isAdmin = message.sender_kind === 'admin'

                      return (
                        <div
                          key={message.id}
                          className={`flex ${isMine ? 'justify-end' : 'justify-start'}`}
                        >
                          <div
                            className={`max-w-[80%] rounded-2xl px-4 py-3 shadow-sm ${
                              isMine
                                ? 'bg-slate-900 text-white'
                                : isAdmin
                                  ? 'border border-amber-200 bg-amber-50 text-slate-900'
                                  : 'border border-slate-200 bg-slate-50 text-slate-900'
                            }`}
                          >
                            {!isMine ? (
                              <div className="mb-1 text-xs font-semibold opacity-70">
                                {message.sender_display_name}
                              </div>
                            ) : null}

                            <div className="whitespace-pre-wrap text-sm leading-6">
                              {message.body}
                            </div>
                            {bugFeedback.filter(item => item.message_id === message.id).map(item => (
                              <ResolutionFeedback key={item.delivery_id} item={item} onChanged={async () => { if (activeThreadId) await loadBugFeedback(activeThreadId) }}/>
                            ))}

                            <div
                              className={`mt-2 text-[11px] ${
                                isMine ? 'text-slate-300' : 'text-slate-400'
                              }`}
                            >
                              {formatDateTime(message.created_at, locale)}
                            </div>
                          </div>
                        </div>
                      )
                    })
                  )}
                </div>

                <form
                  onSubmit={handleSendMessage}
                  className="border-t border-slate-200 bg-white p-4"
                >
                  {activeThread ? (
                    activeThread.can_reply ? (
                      <div className="flex items-end gap-3">
                        <textarea
                          value={draft}
                          onChange={e => setDraft(e.target.value)}
                          placeholder={composerPlaceholder}
                          rows={3}
                          className="min-h-[84px] flex-1 resize-none rounded-2xl border border-slate-300 px-4 py-3 text-sm text-slate-700 outline-none placeholder:text-slate-400 focus:border-slate-400"
                        />
                        <button
                          type="submit"
                          disabled={!draft.trim() || sending}
                          className="rounded-2xl bg-slate-900 px-5 py-3 text-sm font-medium text-white transition disabled:cursor-not-allowed disabled:opacity-50"
                        >
                          {sending ? t('inbox.sending') : t('inbox.send')}
                        </button>
                      </div>
                    ) : (
                      <div className="rounded-2xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-800">
                        {bugFeedback.length ? t('inbox.bugFeedbackOnly', { defaultValue: 'Use the feedback options on the bug resolution message to respond to the administrator.' }) : t('inbox.adminNoReplies')}
                      </div>
                    )
                  ) : composeTarget ? (
                    <div className="flex items-end gap-3">
                      <textarea
                        value={draft}
                        onChange={e => setDraft(e.target.value)}
                        placeholder={composerPlaceholder}
                        rows={3}
                        className="min-h-[84px] flex-1 resize-none rounded-2xl border border-slate-300 px-4 py-3 text-sm text-slate-700 outline-none placeholder:text-slate-400 focus:border-slate-400"
                      />
                      <button
                        type="submit"
                        disabled={!draft.trim() || sending}
                        className="rounded-2xl bg-slate-900 px-5 py-3 text-sm font-medium text-white transition disabled:cursor-not-allowed disabled:opacity-50"
                      >
                        {sending ? t('inbox.sending') : t('inbox.send')}
                      </button>
                    </div>
                  ) : null}
                </form>
              </>
            )}
          </section>
        </div>
      )}
    </div>
  )
}
