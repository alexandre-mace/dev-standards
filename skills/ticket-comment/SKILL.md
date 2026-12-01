---
name: ticket-comment
description: Takes a comment left on a ticket already handled, reads the session that handled it without reopening it, and carries the follow-up here from that session's context instead of from zero. Triggers - a pasted comment or reply on a ticket, "on a un retour sur le ticket", "handle comment".
---

# Ticket comment

`$ARGUMENTS` holds the comment, and usually the ticket's link or title with it.

The session that handled the ticket knows what was decided, what was tested and what was
left out. A new session rebuilding that from the diff loses all three, so this one reads
them from that session's transcript, then does the work itself.

## Find the session

- Search the transcripts of every session, archived ones included
  (`search_session_transcripts`, `include_archived: true`), on the ticket's full title
  exactly as it was pasted, then on a phrase of its text. The search reads what was typed,
  never the sidebar title, and a fragment of a title ("DPC v3/4") matches every session
  that ever named the topic.
- Several hits: the one is the session whose snippet shows the ticket pasted as the
  request, not a session that only mentioned it. Still ambiguous, ask, naming each
  candidate with its title and last activity.
- These tools exist only in the desktop app's Code tab. Elsewhere, say so and treat the
  comment as not found.
- The reply opens on the verdict, before any work: found, with a link to the session, or
  not found, with each string searched. Starting work without that line hides whether the
  original session was missed.

## Found

Read the session, never wake it: no unarchiving, no message sent to it. Sent there, the
work left this conversation, the session came back into the sidebar dragging its whole
unrelated history, and the dry run asked for was skipped, since a peer's message is not
the user's go.

- Read it with `list_events`, which leaves it as it is, paging back with `before_uuid`
  to where the ticket was pasted and through its debrief. Keep what was decided, tested
  and left out.
- Tool calls show there as « (called Bash) », without the command: take the commands
  from the repository (the branch, `git log --grep`, the console command run) or from
  `search_session_transcripts`, which reads tool output.
- The work runs in that session's folder (its `cwd`), whatever folder this one opened in.

Then run the follow-up here as `/ticket` defines it, with that context, every gate
included: a dry run waits for the user's go in this conversation. A change starts a new
branch from `origin/main` when the first one is merged, and ships as the first one would
have. A question gets its answer drafted for whoever asked, ready to paste under the comment.

## Not found

Stop there and ask for the ticket's title as it was first pasted, unless it was searched
already. A session missed costs the whole context the comment needed. Once the user
confirms none exists, the comment becomes a ticket of its own: run `/ticket` on it, with
the original ticket as its context.
