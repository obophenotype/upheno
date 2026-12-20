# External mappings

Mapping sets provided by other groups. One SSSOM TSV per source, listed in
`EXTERNAL_CURATED_MAPPINGS` or `EXTERNAL_LEXICAL_MAPPINGS` in `src/ontology/upheno.Makefile`,
with a download rule there. Refresh them with `MIR=true`; otherwise the committed copy is used.

`make harmonisation_report` (also run by `update_manual_alignments`, not by the release) uses
them as evidence next to our own cross-species mappings and writes
`src/ontology/reports/upheno-harmonisation-opportunities.tsv`. Its `source` column says which
sets have a pair. All exact matches of a curated set are used. Exact matches of a lexical set are
used only between two term labels, and only where no curated set contradicts them (the same two
terms with another predicate, or an exact match of either term to a different term). The report
is a worklist: placements are fixed through `../upheno-species-independent-manual.sssom.tsv`
and the no-EQ templates (as in #1065), EQs upstream.

| File | Source | Kind | Notes |
|---|---|---|---|
| `mp-hp-mgi-all.sssom.tsv` | [MGI, mh_mapping_initiative](https://github.com/mapping-commons/mh_mapping_initiative) `mp_hp_mgi_all.sssom.tsv` | curated | MGI's manual MP-HP mappings (exact, broad, narrow, related, close). In HMDC these override the lexical ones. |
| `mp-hp-mgi-lex.sssom.tsv` | [MGI, mh_mapping_initiative](https://github.com/mapping-commons/mh_mapping_initiative) `mp_hp_mgi_lex.tsv` | lexical | Label and synonym matches, not routinely reviewed. MGI regenerates it after each MP release (about monthly). `subject_match_field` and `object_match_field` are swapped in MGI's file (an MP subject has `HP term label`); this does not matter for label-to-label matches. |
