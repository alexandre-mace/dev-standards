# Secrets

A command that reads a secret never prints it: a password, a token, a DSN with its
credentials, an add-on's API response. The output carries only what was asked of it
(the variable is set, its length, its host, a hash to compare), computed on the remote
side or in the pipe. Masking with `sed` is not that: a regex that matches nothing lets
the whole line through. Seen three times in one day: an add-on's JSON read with
`head -c`, a `MAILER_DSN` whose `sed` replaced nothing, and a connection URL. Each
printed secret sits in the transcript and goes to the model, and it is rotated unless
Alexandre decides otherwise.

A `.env.local` holds only local values or keys dedicated to development, read-only where
the service allows it. A production key lives in the host's variables, never there: a
check that needs it goes through `/prod-sql`.
