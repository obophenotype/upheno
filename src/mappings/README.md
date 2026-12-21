# Directory for managing SSSOM mappings files

## MGI's MP-HP mappings

`mp-hp-mgi-all.sssom.tsv` and `mp-hp-mgi-lex.sssom.tsv` are mirrored by ODK (`maintenance: mirror` in `src/ontology/upheno-odk.yaml`) from [mapping-commons/mh_mapping_initiative](https://github.com/mapping-commons/mh_mapping_initiative) (`mp_hp_mgi_all.sssom.tsv`, `mp_hp_mgi_lex.tsv`). Refresh them with `make refresh_mgi_mappings` (in `src/ontology`); every other target, the release included, uses the committed copies.

- `mp-hp-mgi-all`: MGI's manual curation (exact, broad, narrow, related, close). In HMDC it overrides the lexical set.
- `mp-hp-mgi-lex`: lexical label and synonym matches, not routinely reviewed. MGI regenerates it after each MP release (about monthly). Its `subject_match_field` and `object_match_field` are swapped (rows with an MP subject say `HP term label`).

Every `skos:exactMatch` of the curated set counts, and every `skos:exactMatch` of the lexical set, whatever field it matched on, unless the curated set contradicts it (the same two terms with another predicate, or an exact match of either term to a different term). `update_manual_alignments` adds them to the cross-species input of `create-upheno-groupings` (`add-cross-species-mappings`), where they replace our own purely lexical matches that link one of their terms to a different term of the partner's ontology. Where exact matches put terms with different uPheno classes into one group, the group goes to `conflicts_manual_resolution.tsv`. `make harmonisation_report` (run by `update_manual_alignments`, not by the release) uses them as evidence next to our own cross-species mappings and writes `src/ontology/reports/upheno-harmonisation-opportunities.tsv` (committed), with a `source` column saying which sets have a pair. It is a worklist: placements are fixed through `upheno-species-independent-manual.sssom.tsv` and the no-EQ templates (as in #1065), EQs upstream.

Neither file passes `make validate_mappings` (the match fields of the lexical set are free text, not CURIEs; the last rows of the curated set have a column less). The pipeline reads them as plain TSV, and `make normalize_mappings` leaves them alone.
