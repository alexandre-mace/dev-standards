---
name: ticket-comment
description: Takes a comment left on a ticket already handled and hands it to the session that handled it, so the follow-up starts from that session's context instead of from zero. Triggers - a pasted comment or reply on a ticket, "on a un retour sur le ticket", "handle comment".
---

# Ticket comment

`$ARGUMENTS` holds the comment, and usually the ticket's link or title with it.

The session that handled the ticket knows what was decided, what was tested and what was
left out. A new session rebuilding that from the diff loses all three, so the comment goes
back to it.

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

Unarchive the session if it is archived, then send it the comment with the ticket's title
and one line on what is asked: a change, a question to answer, or a remark that needs no
code. Report in one line with a link to the session, and stop: the work happens there.

The session receiving it runs the follow-up as `/ticket` defines it. A change starts a new
branch from `origin/main` when the first one is merged, and ships as the first one would
have. A question gets its answer drafted for whoever asked, ready to paste under the comment.

## Not found

Stop there and ask for the ticket's title as it was first pasted, unless it was searched
already. A session missed costs the whole context the comment needed. Once the user
confirms none exists, the comment becomes a ticket of its own: run `/ticket` on it, with
the original ticket as its context.
