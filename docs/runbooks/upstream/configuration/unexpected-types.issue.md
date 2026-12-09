A field with an unexpected type makes `jq` fail, and almost the whole status line disappears. A newline in the model name also shifts or drops the following fields.

Proposal: treat such a field as absent, so only its own segment is missing.
