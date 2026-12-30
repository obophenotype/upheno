## Customize Makefile settings for upheno
## 
## If you need to customize your Makefile, make
## changes here rather than in the main Makefile

SSPOS = mp hp zp dpo wbphenotype xpo planp ddpheno fypo apo mgpo phipo

%.db: %.owl
	@rm -f $*.db
	@rm -f .template.db
	@rm -f .template.db.tmp
	@rm -f $*-relation-graph.tsv.gz
	RUST_BACKTRACE=full semsql make $*.db -P config/prefixes.csv
	@rm -f .template.db
	@rm -f .template.db.tmp
	@rm -f $*-relation-graph.tsv.gz
	@test -f $*.db || (echo "Error: File not found!" && exit 1)

.PRECIOUS: %.db

%.db.gz: %.db
	gzip -c $< > $@
.PRECIOUS: %.db.gz

###############################
#### Mappings and reports #####
###############################

$(TMPDIR)/upheno-species-lexical.csv: upheno.owl
	$(ROBOT) query -f csv -i $< --query ../sparql/phenotype-classes-labels.sparql $@

$(TMPDIR)/upheno-species-lexical-oak.sssom.tsv: upheno.db
	runoak -i sqlite:$< lexmatch -R config/upheno-match-rules.yaml -o $@

# Currently only the oak lexical match is used for the upheno-lexical.sssom.tsv
# Should this be a merge of the upheno-species-independent.sssom.tsv and oak lexical match?
# sssom filter needs pansql, which the ODK image does not install (config/python-packages.txt).
$(MAPPINGDIR)/upheno-lexical.sssom.tsv: $(TMPDIR)/upheno-species-lexical-oak.sssom.tsv | install_python_dependencies
	sssom filter $< -o $@ --predicate_id skos:exactMatch

$(TMPDIR)/upheno-mapping-logical.csv: upheno.owl
	$(ROBOT) query -f csv -i $< --query ../sparql/cross-species-mappings.sparql $@
	#echo "SKIP $@"

$(REPORTDIR)/upheno-associated-entities.csv: upheno.owl
	# TODO replace with relationgraph
	#$(ROBOT) materialize --reasoner ELK -i $< --term "<http://purl.obolibrary.org/obo/UPHENO_0000001>" -o $(TMPDIR)/mat_upheno.owl
	#$(ROBOT) query -i tmp/mat_upheno.owl -f csv --query ../sparql/phenotype_entity_associations.sparql $@
	touch $@

# uPheno -> OBA mappings (UPHENO:phenotypeToTrait). SLOW: this merges upheno.owl with the full
# OBA and materialises has_part over all of it, so it is not part of the release or CI (the
# upheno-oba product is commented out in upheno-odk.yaml for the same reason). Run it by hand
# with `make update_oba_mappings` (see below) and commit the result.
# No prerequisite on upheno.owl on purpose (same as place_groupings): we want the existing
# build, not a rebuild.
$(TMPDIR)/oba.owl:
	curl -L $(OBOBASE)/oba.owl --create-dirs -o $@ --retry 4 --max-time 400

$(TMPDIR)/upheno-oba.owl: $(TMPDIR)/oba.owl $(COMPONENTSDIR)/upheno-haspart-characteristicofpartof-chain.owl
	test -f upheno.owl
	$(ROBOT) merge -i upheno.owl -i $(TMPDIR)/oba.owl -i $(COMPONENTSDIR)/upheno-haspart-characteristicofpartof-chain.owl \
		remove --axioms DisjointClasses \
		remove --term rdfs:label --select complement --select annotation-properties \
		materialize --term BFO:0000051 \
		query --update ../sparql/pheno_trait.ru \
		reason reduce \
		query --update ../sparql/pheno_trait_materialise.ru -o $@

$(TMPDIR)/upheno-oba.json: $(TMPDIR)/upheno-oba.owl
	$(ROBOT) convert -i $(TMPDIR)/upheno-oba.owl -o $@

$(MAPPINGDIR)/upheno-oba.sssom.tsv: $(TMPDIR)/upheno-oba.json
	sssom parse $(TMPDIR)/upheno-oba.json -I obographs-json -C merged -F UPHENO:phenotypeToTrait -o $@

# NOT USED IN PIPELINE
#$(MAPPINGDIR)/upheno-oba.kgx: $(TMPDIR)/upheno-oba.json
#	kgx transform --input-format obojson \
#                  --output $@ \
#                  --output-format tsv \
#                  $(TMPDIR)/upheno-oba.json
#	awk 'NR==1 || /UPHENO:phenotypeToTrait/' $(MAPPINGDIR)/upheno-oba.kgx_edges.tsv > $(TMPDIR)/upheno-oba.kgx_edges.tsv
#	mv $(TMPDIR)/upheno-oba.kgx_edges.tsv $(MAPPINGDIR)/upheno-oba.kgx_edges.tsv
#	rm $(MAPPINGDIR)/upheno-oba.kgx_nodes.tsv
#	touch $@

# Uberon publishes its cross-species mappings with every release, so we no longer need
# the mirror to extract them. Refreshed like any remote resource: with MIR=false (CI,
# prepare_release.sh) the committed file is used.
UBERON_SSSOM_URL = https://github.com/obophenotype/uberon/releases/latest/download/uberon.sssom.tsv

ifeq ($(MIR),true)
$(MAPPINGDIR)/uberon.sssom.tsv: .FORCE
	wget -nv $(UBERON_SSSOM_URL) -O $@.tmp && mv $@.tmp $@
endif

# MGI's MP-HP mapping sets, mirrored by ODK (mp-hp-mgi-all, mp-hp-mgi-lex in upheno-odk.yaml):
# the exact matches of the curated set are extra input to the grouping pipeline, both sets are
# evidence for the harmonisation report. The lexical set is not reviewed by hand, so it does not
# feed the groupings.
EXTERNAL_CURATED_MAPPINGS = $(MAPPINGDIR)/mp-hp-mgi-all.sssom.tsv
EXTERNAL_LEXICAL_MAPPINGS = $(MAPPINGDIR)/mp-hp-mgi-lex.sssom.tsv
EXTERNAL_MAPPINGS = $(EXTERNAL_CURATED_MAPPINGS) $(EXTERNAL_LEXICAL_MAPPINGS)

# Every target reads the committed copies; only `make refresh_mgi_mappings` downloads them again.
# ODK downloads mirrored sets into $(TMPDIR)/download-sssom-<id>.sssom.tsv and copies that over the
# committed file if it exists, and with MIR=true its phony download-sssom-<id> runs on every build
# that needs the file. Unless MGI_REFRESH=true, those download targets only remove the temporary
# file, so ODK's copy step keeps the committed one.
.PHONY: refresh_mgi_mappings
refresh_mgi_mappings:
	$(MAKE) MIR=true MGI_REFRESH=true $(EXTERNAL_MAPPINGS)

ifeq ($(MIR),true)
ifneq ($(MGI_REFRESH),true)
download-sssom-mp-hp-mgi-all download-sssom-mp-hp-mgi-lex: | $(TMPDIR)
	rm -f $(TMPDIR)/$@.sssom.tsv
endif
endif

# sssom-cli would rewrite the mirrored files (column order, header, sort), so normalize_mappings
# leaves them as MGI publishes them. validate_mappings still checks them.
MIRRORED_MAPPINGS = mp-hp-mgi-all mp-hp-mgi-lex
normalize_mappings:
	$(MAKE_FAST) $(foreach n,$(filter-out $(MIRRORED_MAPPINGS),$(MAPPINGS)),normalize-sssom-$(n))

# ODK 1.7 runs validate_mappings (sssom-cli) in make test. These sets do not load yet: the apo-*
# sets have no SSSOM metadata, the manual set is a header-less pipeline input (its metadata comes
# from config/upheno-species-independent.sssom.yml) and the cross-species set uses
# semapv:LexicalAndLogicalMatching, which is not a valid justification. Drop a set from this list
# once make validate-sssom-<id> passes for it.
UNVALIDATED_MAPPINGS = apo-go apo-oba apo-pato upheno-species-independent-manual upheno-cross-species
validate_mappings:
	$(MAKE_FAST) $(foreach n,$(filter-out $(UNVALIDATED_MAPPINGS),$(MAPPINGS)),validate-sssom-$(n))

$(REPORTDIR)/%_phenotype_data.csv: $(MIRRORDIR)/%.owl $(SPARQLDIR)/%_phenotypes.sparql
	$(ROBOT) query -f csv -i $< --query $(SPARQLDIR)/$*_phenotypes.sparql $@

$(REPORTDIR)/upheno-eq-analysis.csv: $(foreach n,$(SSPOS), $(REPORTDIR)/$(n)_phenotype_data.csv)
	python3 ../scripts/upheno_build.py compute-upheno-statistics \
		--upheno-config ../curation/upheno-config.yaml \
		--pattern-directory ../curation/patterns-for-matching \
		--matches-directory ../curation/pattern-matches \
		--stats-directory $(REPORTDIR)/
	test -f $@

# TODO missing dependency for "a change in a file in ../curation/pattern-matches" which
# is the true dependency here
$(MAPPINGDIR)/upheno-species-independent-eq.sssom.tsv $(MAPPINGDIR)/uberon.sssom.owl: $(MAPPINGDIR)/uberon.sssom.tsv ../templates/obsolete.tsv ../curation/upheno_id_map.txt
	if [ $(COMP) = true ] ; then python3 ../scripts/upheno_build.py create-species-independent-sssom-mappings \
		--upheno-id-map ../curation/upheno_id_map.txt \
		--patterns-dir ../curation/patterns-for-matching \
		--anatomy-mappings $(MAPPINGDIR)/uberon.sssom.tsv \
		--matches-dir ../curation/pattern-matches \
		--obsolete-file-tsv ../templates/obsolete.tsv \
		--output-file-tsv $(MAPPINGDIR)/upheno-species-independent-eq.sssom.tsv \
		--output-file-owl $(MAPPINGDIR)/upheno-species-independent-eq.sssom.owl; fi

$(MAPPINGDIR)/upheno-species-independent.sssom.tsv: $(MAPPINGDIR)/upheno-species-independent-eq.sssom.tsv $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv
	sssom parse $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv -I tsv --metadata config/upheno-species-independent.sssom.yml -o $(TMPDIR)/upheno-species-independent-with-meta.sssom.tsv
	sssom merge $(MAPPINGDIR)/upheno-species-independent-eq.sssom.tsv $(TMPDIR)/upheno-species-independent-with-meta.sssom.tsv  -o $(TMPDIR)/upheno-species-independent-merged.sssom.tsv
	sssom invert $(TMPDIR)/upheno-species-independent-merged.sssom.tsv -o $(TMPDIR)/upheno-species-independent-inverted.sssom.tsv
	sssom sort $(TMPDIR)/upheno-species-independent-inverted.sssom.tsv -o $(TMPDIR)/upheno-species-independent-sorted.sssom.tsv
	# sssom merge mints a random mapping_set_id; drop it so the fixed one from the metadata file applies (#1045)
	grep -v '^# mapping_set_id:' $(TMPDIR)/upheno-species-independent-sorted.sssom.tsv > $(TMPDIR)/upheno-species-independent-noid.sssom.tsv
	sssom parse $(TMPDIR)/upheno-species-independent-noid.sssom.tsv -I tsv --metadata config/upheno-species-independent.sssom.yml -C merged -o $@

$(MAPPINGDIR)/upheno-cross-species.sssom.tsv: $(TMPDIR)/upheno-species-lexical.csv $(TMPDIR)/upheno-mapping-logical.csv
	mkdir -p $(TMPDIR)/cross-species/
	python3 ../scripts/upheno_build.py generate-cross-species-mappings --species-lexical $(TMPDIR)/upheno-species-lexical.csv -m $(TMPDIR)/upheno-mapping-logical.csv -o $(TMPDIR)/cross-species/
	sssom parse $(TMPDIR)/cross-species/upheno_custom_mapping.sssom.tsv --metadata config/upheno-cross-species.sssom.yml -C merged -o $@

# Note I removed the dependency on the TSV file here as it would be cyclic. A better solution is needed
$(MAPPINGDIR)/%.sssom.owl:
	sssom convert $(MAPPINGDIR)/$*.sssom.tsv -O ttl -o $(TMPDIR)/$*.sssom.ttl
	$(ROBOT) query -i $(TMPDIR)/$*.sssom.ttl --update ../sparql/sssom-to-owl.ru -o $@

semsim/upheno-0.4.semsimian.tsv: upheno.db $(IMPORTDIR)/all_phenotype_terms.txt
	runoak --stacktrace -vvv -i semsimian:sqlite:upheno.db similarity -p i \
	--set1-file $(IMPORTDIR)/all_phenotype_terms.txt \
	--set2-file $(IMPORTDIR)/all_phenotype_terms.txt \
	--min-jaccard-similarity 0.4 -O csv -o $@

custom_reports: $(REPORTDIR)/upheno-associated-entities.csv \
    $(REPORTDIR)/upheno-eq-analysis.csv

##########################################
####### uPheno release artefacts #########
##########################################

$(TMPDIR)/upheno-subclasses.csv: #upheno.owl
	$(ROBOT) query -f csv -i upheno.owl --query ../sparql/metadata.sparql $@

# Generate grouping classes for cases where no EQ exists. The cross-species input gets the exact
# matches of MGI's curated MP-HP set (#1013) between terms that have no uPheno class yet, minus
# pairs with a term that is not a current class in the merged import. Pairs with a placed term
# go to curators instead (placement fixes through upheno-species-independent-manual.sssom.tsv).
# Alignments that only exist through an MGI edge are written to
# upheno-species-independent-manual.sssom.tsv as semapv:MappingChaining, with MGI's
# mapping_set_id as mapping_source and the MGI pair in the comment.
.PHONY: update_manual_alignments
update_manual_alignments: $(TMPDIR)/upheno-subclasses.csv $(EXTERNAL_CURATED_MAPPINGS)
	test -f $(IMPORTDIR)/merged_import.owl
	python3 ../scripts/upheno_build.py add-cross-species-mappings \
		--cross-species-mapping $(MAPPINGDIR)/upheno-cross-species.sssom.tsv \
		$(foreach f,$(EXTERNAL_CURATED_MAPPINGS),--curated-mapping $(f)) \
		--ontology $(IMPORTDIR)/merged_import.owl \
		--species-independent-mapping $(MAPPINGDIR)/upheno-species-independent.sssom.tsv \
		--species-independent-mapping $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv \
		--output $(TMPDIR)/upheno-cross-species-for-groupings.sssom.tsv
	python3 ../scripts/upheno_build.py create-upheno-groupings \
		--cross-species-mapping $(TMPDIR)/upheno-cross-species-for-groupings.sssom.tsv \
		--species-independent-mapping $(MAPPINGDIR)/upheno-species-independent.sssom.tsv \
		--upheno-subclasses $(TMPDIR)/upheno-subclasses.csv \
		--start-id 7000000 \
		--non-eq-groupings $(TEMPLATEDIR)/upheno-ssspo-groupings-no-eq.tsv \
		--non-eq-alignments $(TEMPLATEDIR)/upheno-ssspo-alignments-no-eq.tsv \
		--non-eq-species-independent-mapping $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv \
		--obsolete-template $(TEMPLATEDIR)/obsolete.tsv
	$(MAKE) place_groupings
	$(MAKE) harmonisation_report

# Harmonisation opportunities (#1047, #1048): exact cross-species pairs (ours, MGI's curated and
# lexical sets, see the source column) whose terms sit under different uPheno classes, how their
# EQs differ, and our lexical matches that an external exact match contradicts. A worklist for
# fixing EQs upstream or placements through upheno-species-independent-manual.sssom.tsv, not
# applied by the pipeline. Like place_groupings, it reads the files as they are and rebuilds
# none of them; refresh the MGI sets with refresh_mgi_mappings first. The report is committed,
# it is the worklist the two issues point at.
.PHONY: harmonisation_report
harmonisation_report: $(EXTERNAL_MAPPINGS) | $(REPORTDIR)
	test -f $(IMPORTDIR)/merged_import.owl
	python3 ../scripts/upheno_build.py report-harmonisation \
		--cross-species-mapping $(MAPPINGDIR)/upheno-cross-species.sssom.tsv \
		$(foreach f,$(EXTERNAL_CURATED_MAPPINGS),--curated-mapping $(f)) \
		$(foreach f,$(EXTERNAL_LEXICAL_MAPPINGS),--lexical-mapping $(f)) \
		--species-independent-mapping $(MAPPINGDIR)/upheno-species-independent.sssom.tsv \
		--species-independent-mapping $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv \
		--dosdp-data-directory $(PATTERNDIR)/data \
		--patterns-directory $(PATTERNDIR)/dosdp-dev --patterns-directory $(PATTERNDIR)/dosdp-patterns-curated \
		--labels-ontology $(IMPORTDIR)/merged_import.owl --labels-ontology $(PATTERNDIR)/definitions.owl \
		--labels-ontology $(COMPONENTSDIR)/upheno-manual-curation.owl \
		--output $(REPORTDIR)/upheno-harmonisation-opportunities.tsv

# Rebuild src/mappings/upheno-oba.sssom.tsv from the existing upheno.owl and a fresh OBA.
# Slow and run by hand only, see the upheno-oba rules at the top of this file.
.PHONY: update_oba_mappings
update_oba_mappings:
	rm -f $(TMPDIR)/oba.owl $(TMPDIR)/upheno-oba.owl $(TMPDIR)/upheno-oba.json
	$(MAKE) $(MAPPINGDIR)/upheno-oba.sssom.tsv

# Compute grouping parents (#1053) from the last build, not from upheno.obo directly. The release
# is reduced: once a grouping G sits under X, reduce drops the members' asserted is_a X
# (M -> G -> X), so computing from the release would flip X on every other run (#1071). So:
# merge the components back in (restores the asserted uPheno edges, e.g. from upheno-alignments),
# drop every grouping class without bridging its edges (--preserve-structure false, otherwise
# M -> G -> X becomes an asserted M -> X and computed parents confirm themselves), and re-reason.
# OTHER_SRC includes upheno-manual-curation.owl, which is built from computed_parent. That is only
# safe because the UPHENO_7* remove drops every axiom mentioning a grouping class (all but its 8
# root-level UPHENO_3000xxx axioms). Don't narrow the selector (e.g. to template ids): it makes
# this circular again.
# Rebuilt on every run, because the inputs change outside make. No prerequisite on upheno.owl
# on purpose (same as upheno-subclasses.csv above): we want the existing build, not a rebuild.
.PHONY: place_groupings
place_groupings:
	test -f upheno.owl
	$(ROBOT) merge -i upheno.owl $(patsubst %, -i %, $(OTHER_SRC)) \
		remove --select "<http://purl.obolibrary.org/obo/UPHENO_7*>" --preserve-structure false \
		reason --reasoner ELK --equivalent-classes-allowed all --exclude-tautologies structural \
		convert --check false -f obo -o $(TMPDIR)/upheno-without-groupings.obo
	python3 ../scripts/upheno_build.py place-upheno-groupings \
		--ontology $(TMPDIR)/upheno-without-groupings.obo \
		--mappings $(MAPPINGDIR)/upheno-species-independent-manual.sssom.tsv \
		--groupings $(TEMPLATEDIR)/upheno-ssspo-groupings-no-eq.tsv

# $(MAPPINGDIR)/upheno-cross-species.sssom.tsv is a dependency here because that goal
# is responsible for generating $(TMPDIR)/cross-species/upheno_lexical_mapping.robot.template.tsv as well
$(TMPDIR)/upheno-incl-lexical-match-equivalencies.owl: upheno.owl $(MAPPINGDIR)/upheno-cross-species.sssom.tsv
	$(ROBOT) template -i $< --merge-before --template $(TMPDIR)/cross-species/upheno_lexical_mapping.robot.template.tsv \
   		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ --output $@.tmp.owl && mv $@.tmp.owl $@
.PRECIOUS: .$(TMPDIR)/upheno-incl-lexical-match-equivalencies.owl

upheno-equivalence-model.owl: $(TMPDIR)/upheno-incl-lexical-match-equivalencies.owl
	$(ROBOT) merge -i $< \
	  query --update ../sparql/upheno-equivalence-model.ru \
	  reason \
	    --reasoner ELK \
	  filter \
	    --term "http://purl.obolibrary.org/obo/UPHENO_0001001" \
	    --select "self descendants equivalents annotations" \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
	    --output $@

# The old model is frozen: the metazoa.owl PURL it was built from is dead and no release ever
# shipped metazoa.owl (#1050), so rebuild it from a pinned release copy of itself. Every release
# since 2025-08-16 ships the same old model, re-filtering it below is idempotent.
UPHENO_OLD_MODEL_SOURCE = https://github.com/obophenotype/upheno/releases/download/v2025-08-16/upheno-old-model.owl

$(TMPDIR)/upheno-old-metazoa.owl:
	curl -fsSL $(UPHENO_OLD_MODEL_SOURCE) -o $@
.PRECIOUS: $(TMPDIR)/upheno-old-metazoa.owl

$(EDIT_PREPROCESSED): $(SRC)
	$(ROBOT) merge -i $< -i imports/merged_import.owl convert --format ofn --output $@

upheno-old-model.owl: $(TMPDIR)/upheno-old-metazoa.owl
	$(ROBOT) remove -i $< --axioms DisjointClasses \
		remove --axioms DisjointUnion \
		remove --axioms DifferentIndividuals \
		remove --axioms NegativeObjectPropertyAssertion \
		remove --axioms NegativeDataPropertyAssertion \
		remove --axioms FunctionalObjectProperty \
		remove --axioms InverseFunctionalObjectProperty \
		remove --axioms ReflexiveObjectProperty \
		remove --axioms IrrefexiveObjectProperty \
		remove --axioms DisjointObjectProperties \
		remove --axioms FunctionalDataProperty \
		remove --axioms DisjointDataProperties \
		remove --term owl:Nothing \
		remove --axioms "annotation" \
		reason --reasoner ELK \
		filter \
			--term "http://purl.obolibrary.org/obo/UPHENO_0001001" \
			--select "self descendants equivalents" \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		-o $@

upheno-curated.owl: upheno-basic.owl
	$(ROBOT) merge -i upheno-basic.owl \
		query --update ../sparql/rearrange-upheno.ru \
		reduce \
		query --update ../sparql/rearrange-upheno-top.ru \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		convert -f owl -o $@

upheno-curated-with-sspo.owl: upheno.owl
	$(ROBOT) merge -i upheno.owl \
		query --update ../sparql/rearrange-upheno.ru \
		reduce \
		query --update ../sparql/rearrange-upheno-top.ru \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		convert -f owl -o $@

upheno-base-with-bridge.owl: upheno-base.owl $(COMPONENTSDIR)/upheno-bridge.owl
	$(ROBOT) merge -i upheno-base.owl -i $(COMPONENTSDIR)/upheno-bridge.owl \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		convert -f owl -o $@

###### uPheno pipeline

upheno:
	####### Step 0: Housekeeping ########
	$(MAKE) prepare_patterns_for_matching -B

	####### Step 1: download sources and match patterns ########
	$(MAKE) upheno_prepare -B

	####### Step 2: uPheno intermediate layer and species-profiles ########
	$(MAKE) upheno_create_profiles -B

upheno_prepare: ../curation/upheno-config.yaml
	# In this first part of the pipeline, the following steps are executed 
	# (comprehensive configuration of the pipeline can be found in ../curation/upheno-config.yaml)

	# 1. Download all patterns from a set of specified repositories (see config file 'pattern_repos'.)
	#    Optionally, pattern fillers can be replaced by owl:Thing, so that logical definitions with unaligned fillers but 
	#    otherwise matching patterns are considered positive matches
	# 2. Download all source ontologies (see config file: 'sources')
	#    Ontologies are merged and converted two OWL using ROBOT.
	#    For bridge ontologies, a special mode 'xref', allows to try and exploit xrefs directly to construct 
	#    a subclass-of alignment; these should be replaced by proper alignments over time.
	# 3. Prepare phenotype ontologies for matching.
	#    Phenotype ontologies with all their imports (a special imports module) are merged. Taxon restrictions
	#    are introduced and labels rewritten.
	# 4. Match patterns: All patterns as downloaded in step 1.1 are matched agains all phenotype ontologies.
	#    This results in one tsv file with matches per phenotype ontology and pattern.
	python ../scripts/upheno_prepare.py ../curation/upheno-config.yaml

upheno_create_profiles: ../curation/upheno-config.yaml
	# 1. Extract uPheno fillers from pattern matches (step 1.4). The primary bearer is filled up, 
	#    i.e. every class between the pattern filler and a particular species specific filler class is instantiated
	#    (minus a blacklist)
	# 2. For every profile (config 'upheno_combinations'), create a new directory, then compile all patterns 
	#    from the previous step using dosdp. Add taxon restrictions 
	python ../scripts/upheno_create_profiles.py ../curation/upheno-config.yaml
	test -f ../curation/upheno-release-prepare/all/upheno_layer.owl

############################
###### Components ##########
############################

$(TEMPLATEDIR)/phenotypes-without-patterns.tsv:
	wget "https://docs.google.com/spreadsheets/d/1TDDGUKLME28ZLE5YayXNOwAkBD7jDoAgLPuTkYoMAs0/pub?gid=1901003626&single=true&output=tsv" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

$(TEMPLATEDIR)/phenotype-alignments.tsv:
	wget "https://docs.google.com/spreadsheets/d/1TDDGUKLME28ZLE5YayXNOwAkBD7jDoAgLPuTkYoMAs0/pub?gid=1305526284&single=true&output=tsv" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

$(TEMPLATEDIR)/phenotype-top-level.tsv:
	wget "https://docs.google.com/spreadsheets/d/1TDDGUKLME28ZLE5YayXNOwAkBD7jDoAgLPuTkYoMAs0/pub?gid=627170903&single=true&output=tsv" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

$(TEMPLATEDIR)/root-alignments.tsv:
	wget "https://docs.google.com/spreadsheets/d/1TDDGUKLME28ZLE5YayXNOwAkBD7jDoAgLPuTkYoMAs0/pub?gid=1260598340&single=true&output=tsv" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

$(TEMPLATEDIR)/axiom-injections.tsv:
	wget "https://docs.google.com/spreadsheets/d/e/2PACX-1vRx0gi2I-Ks14LGNibiy6YzW-3A45_jZOnYsBNmaIjF3M8vrXboJwBYle525RXVscXhGGlOzGe05VhX/pub?gid=1825106877&single=true&output=tsv" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

## Something in the dependency chain is still broken here.
## This component depends on the mappings which depend on other components
$(COMPONENTSDIR)/upheno-mappings.owl: $(SRC) $(MAPPINGDIR)/upheno-species-independent.sssom.owl $(MAPPINGDIR)/upheno-cross-species.sssom.owl
	$(ROBOT) merge \
		-i $(MAPPINGDIR)/upheno-species-independent.sssom.owl \
		-i $(MAPPINGDIR)/upheno-cross-species.sssom.owl \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		convert -f ofn -o $@

# The query only reads crossSpeciesExactMatch annotations involving uPheno, which all come
# from the mappings. Merging $(SRC) instead pulled in the whole import closure (OOM in CI
# with the 2026-10 import) and read the mappings component from before it was rebuilt.
$(COMPONENTSDIR)/upheno-bridge.owl: $(COMPONENTSDIR)/upheno-mappings.owl $(MAPPINGDIR)/upheno-species-independent.sssom.owl
	$(ROBOT) merge \
			-i $(COMPONENTSDIR)/upheno-mappings.owl \
			-i $(MAPPINGDIR)/upheno-species-independent.sssom.owl \
		query --query $(SPARQLDIR)/construct-upheno-bridge.sparql tmp/bridge.ttl
	$(ROBOT) merge \
		-i tmp/bridge.ttl \
		annotate --ontology-iri $(ONTBASE)/$@ --version-iri $(ONTBASE)/releases/$(TODAY)/$@ \
		convert -f ofn -o $@

####################################
###### Import preparation ##########
####################################

# go has to be relaxed before it can be merged. Overrides the ODK rule, which only converts;
# the download itself is still ODK's download-mirror-go, which only exists with MIR=true.
ifeq ($(MIR),true)
$(MIRRORDIR)/go.owl: download-mirror-go
	@if [ -f $(TMPDIR)/download-mirror-go.owl ]; then \
	        $(ROBOT) relax --input $(TMPDIR)/download-mirror-go.owl \
	                 convert --format ofn --output $@ ; \
	fi
endif


$(IMPORTDIR)/all_phenotype_terms.txt: mirror/merged.owl
	$(ROBOT) query -f csv -i $< --query ../sparql/all_phenotype_terms.sparql $@
	sed -i 's/[?]//g' $@
	sed -i 's/http:[/][/]purl[.]obolibrary[.]org[/]obo[/]//g' $@
	sed -i 's/_/:/g' $@
	

$(IMPORTDIR)/merged_terms_combined.txt: $(ALL_TERMS_COMBINED) $(IMPORTDIR)/all_phenotype_terms.txt
	if [ $(IMP) = true ]; then cat $^ | grep -v ^# | sort | uniq >  $@; fi

ALL_MIRRORS = $(patsubst %, $(MIRRORDIR)/%.owl, $(IMPORTS))
ifeq ($(strip $(MERGE_MIRRORS)),true)
$(MIRRORDIR)/merged.owl: $(ALL_MIRRORS) | all_robot_plugins
	$(ROBOT) merge $(patsubst %, -i %, $(ALL_MIRRORS)) \
		upheno:extract-upheno-relations \
			--root-phenotype UPHENO:0001001 \
			--root-phenotype MP:0000001 \
			--root-phenotype HP:0000118 \
			--root-phenotype WBPhenotype:0000886 \
			--root-phenotype XPO:00000000 \
			--root-phenotype XPO:0000000 \
			--root-phenotype PLANP:00000000 \
			--root-phenotype ZP:0000000 \
			--root-phenotype FBcv:0001347 \
			--root-phenotype FYPO:0000001 \
			--root-phenotype DDPHENO:0010000 \
			--root-phenotype PHIPO:0000505 \
			--root-phenotype MGPO:0001001 \
			--root-phenotype APO:0000017 \
			--relation UPHENO:0000003 --relation UPHENO:0000001 \
		remove --axioms disjoint --preserve-structure false remove --term http://www.w3.org/2002/07/owl#Nothing --axioms logical --preserve-structure false \
		remove --term RO:0000052 --term RO:0002314 --axioms tbox --preserve-structure false \
		remove --axioms equivalent --preserve-structure false \
		remove -T config/terms_to_remove.txt --preserve-structure false \
		query --update ../sparql/rm_declarations.ru \
		convert --format ofn --output $@
.PRECIOUS: $(MIRRORDIR)/merged.owl
endif

$(REPORTDIR)/obsolete_filler_classes.tsv: $(MIRRORDIR)/merged.owl
	$(ROBOT) query -f csv -i $< --query ../sparql/obsolete_filler_classes.sparql $@

add_upheno_ids_to_fillers:
	python3 ../scripts/upheno_build.py add-upheno-ids-to-fillers \
		--upheno-config ../curation/upheno-config.yaml \
		--patterns-directory ../curation/patterns-for-matching \
		--fillers-directory ../curation/upheno-fillers \
		--output-directory ../patterns/data/automatic \
		--tmp-directory ../curation/tmp

# After we run the matching pipeline, we use this to merge the modified pattern matches into
# the unmodified pattern variants.
# @matentzn does not believe this is used anymore, because the method is called as part of the
# matching pipeline.
prepare_dosdp_data_for_generation:
	python3 ../scripts/upheno_build.py postprocess-modified-patterns \
		--upheno-config ../curation/upheno-config.yaml \
		--patterns-directory ../curation/patterns-for-matching \
		--fillers-directory ../curation/upheno-fillers

prepare_patterns_for_matching:
	rm -rf ../curation/patterns-for-matching/*.yaml
	python3 ../scripts/upheno_build.py copy-patterns \
		--upheno-config ../curation/upheno-config.yaml \
		--source-directory ../patterns/dosdp-dev \
		--pattern-directory ../curation/patterns-for-matching

prepare_changed_patterns:
	rm -rf ../curation/changed-patterns/*.yaml
	cp -r ../patterns/dosdp-patterns-curated/*.yaml ../curation/changed-patterns/
	python3 ../scripts/upheno_build.py preprocess-dosdp-patterns \
		--patterns-directory ../curation/patterns-for-matching/ \
		--processed-patterns-directory ../curation/changed-patterns/

prepare_dosdp_patterns_for_generation:
	rm -rf ../patterns/dosdp-patterns/*.yaml
	cp ../curation/changed-patterns/*.yaml ../patterns/dosdp-patterns/
	rm -rf ../patterns/dosdp-patterns/*-modified.yaml
	cp ../patterns/dosdp-patterns-curated/*.yaml ../patterns/dosdp-patterns/

full_patterns_pipeline:
	$(MAKE) prepare_patterns_for_matching -B
	$(MAKE) prepare_changed_patterns -B
	$(MAKE) prepare_dosdp_patterns_for_generation -B

FILE_TO_OBSOLETE_URL="https://docs.google.com/spreadsheets/d/e/2PACX-1vQOEhF0ffls_ALgYT3eLazW2Cn0PdgEozGK7chOaS6Z3g28abWhmy-sz086Xl0c7A-fndEPAEKxPNjv/pub?gid=368192736&single=true&output=tsv"

# Manually curated obsoletions (obsolete/replacement UPHENO CURIEs). The sheet is not used
# right now, but obsolete-classes-from-tsvs needs the file with its header.
tmp/to_obsolete.tsv:
	#wget $(FILE_TO_OBSOLETE_URL) -O $@
	printf 'obsolete\treplacement\n' > $@

obsolete_fillers: $(REPORTDIR)/obsolete_filler_classes.tsv tmp/to_obsolete.tsv
	python3 ../scripts/upheno_build.py obsolete-classes-from-tsvs \
		--obsoleted-template ../templates/obsolete.tsv \
		--obsolete-fillers-file $(REPORTDIR)/obsolete_filler_classes.tsv \
		--to-obsolete-entities-file tmp/to_obsolete.tsv \
		--upheno-id-map ../curation/upheno_id_map.txt \
		--dosdp-tsv-directory ../patterns/data/automatic


base_report:
	$(MAKE) IMP=false PAT=false MIR=false upheno-base.owl -B
	$(ROBOT) report -i upheno-base.owl $(REPORT_LABEL) $(REPORT_PROFILE_OPTS) --fail-on $(REPORT_FAIL_ON) --print 5 -o tmp/$@.tsv

#################################
## Patterns managed on GDocs ####
#################################

abnormalCellularComponent=https://docs.google.com/spreadsheets/d/e/2PACX-1vRx0gi2I-Ks14LGNibiy6YzW-3A45_jZOnYsBNmaIjF3M8vrXboJwBYle525RXVscXhGGlOzGe05VhX/pub?gid=1218954488&single=true&output=tsv

$(PATTERNDIR)/data/automatic/abnormalCellularComponent.tsv:
	wget "$(abnormalCellularComponent)" -O $@.tmp && tr -d '\r' < $@.tmp > $@ && rm $@.tmp

prepare_release:
	@echo "WARNING WARNING WARNING: DO NOT USE THIS COMMAND, use sh prepare_release.sh instead!"

.PHONY: prepare_release_customised
prepare_release_customised: all_odk
	rsync -R $(RELEASE_ASSETS) $(RELEASEDIR) &&\
	mkdir -p $(RELEASEDIR)/patterns && cp -rf $(PATTERN_RELEASE_FILES) $(RELEASEDIR)/patterns &&\
	rm -f $(CLEANFILES) &&\
	echo "Release files are now in $(RELEASEDIR) - now you should commit, push and make a release \
        on your git hosting site such as GitHub or GitLab"

.PHONY: prepare_release_fast
prepare_release_fast:
	$(MAKE) prepare_release_customised IMP=false PAT=false MIR=false COMP=false

# CI downloads the merged import from the latest release instead of rebuilding it
# (see .github/workflows/qc.yml), so every release has to ship it.
RELEASED_ASSETS += $(IMPORTDIR)/merged_import.owl.gz

$(IMPORTDIR)/merged_import.owl.gz: .FORCE
	test -f $(IMPORTDIR)/merged_import.owl
	gzip -c $(IMPORTDIR)/merged_import.owl > $@

public_release: $(IMPORTDIR)/merged_import.owl.gz

# report_on is empty in upheno-odk.yaml so that CI does not spend an hour on a report
# that never fails (fail_on: None). Releases still ship the report on upheno-base.owl.
UPHENO_BASE_REPORT = $(REPORTDIR)/upheno-base.owl-obo-report.tsv
RELEASE_ASSETS += $(UPHENO_BASE_REPORT)
all_assets: $(UPHENO_BASE_REPORT)

reports/validate_profile_owl2dl_upheno.owl.txt:
	echo "SKIP $@"

#################################################################
##################### PHENIO TESTING ############################
#################################################################

# The testing framework is a bit of a hack: Download the latest phenio release
# Delete all axioms uPheno IDs and replace with the new axioms

FEATURE=manual_groupings

tmp/phenio.owl:
	rm -f $@
	wget "https://github.com/monarch-initiative/phenio/releases/latest/download/phenio.owl.gz" -O tmp/phenio.owl.gz
	gunzip tmp/phenio.owl.gz

tmp/trimmed-%.owl: %.owl
	$(ROBOT) merge -i $*.owl \
		filter --select "UPHENO:*" --preserve-structure false --trim false -o $@

tmp/phenio-%.owl: tmp/phenio.owl tmp/trimmed-%.owl
	$(ROBOT) merge -i $< \
		remove --select "UPHENO:*" --preserve-structure false \
		merge -i tmp/trimmed-$*.owl \
		annotate --ontology-iri "http://purl.obolibrary.org/obo/phenio.owl" \
			--version-iri "http://purl.obolibrary.org/obo/phenio/dev/$(VERSION)/$(FEATURE)/phenio-$*.owl" \
			-o $@
.PRECIOUS: tmp/phenio-%.owl

tmp/diff_phenio_%.txt: tmp/phenio-%.owl tmp/phenio.owl
	$(ROBOT) diff --left tmp/phenio.owl --right $< -o $@
.PRECIOUS: tmp/diff_phenio_%.txt

build-phenio-%: 
	$(MAKE) tmp/phenio-$*.owl tmp/diff_phenio_$*.txt

	# This is so phenio is always named the same
	cp tmp/phenio-$*.owl tmp/phenio.owl
	$(MAKE) tmp/phenio.db.gz
	mv tmp/phenio.db.gz tmp/phenio-$*.db.gz

build-phenio-all:
	$(MAKE) build-phenio-upheno IMP=false MIR=false
	$(MAKE) build-phenio-upheno-equivalence-model IMP=false MIR=false

sync-dropbox:
	cp tmp/phenio-upheno-equivalence-model.db.gz ~/Dropbox/phenio-upheno-equivalence-model.db.gz
	cp tmp/phenio-upheno.db.gz ~/Dropbox/phenio-upheno.db.gz


#### OLD MAKEFILE SETTINGS ####

$(TMPDIR)/pattern_schema_checks_dev: $(ALL_PATTERN_FILES) | $(TMPDIR)
	$(PATTERN_TESTER) $(PATTERNDIR)/dosdp-dev/ && touch $@

$(TMPDIR)/pattern_schema_checks_main: $(ALL_PATTERN_FILES) | $(TMPDIR)
	$(PATTERN_TESTER) $(PATTERNDIR)/dosdp-patterns/ && touch $@

../patterns/pattern-dev.owl: $(TMPDIR)/pattern_schema_checks_dev
	$(DOSDPT) prototype --obo-prefixes true --template=../patterns/dosdp-dev --outfile=$@

../patterns/pattern-merged.owl: ../patterns/pattern-dev.owl 
	$(ROBOT) merge -i ../patterns/pattern-dev.owl annotate -V $(ONTBASE)/releases/`date +%Y-%m-%d`/$(ONT)-pattern.owl annotate --ontology-iri $(ONTBASE)/$(ONT)-pattern.owl -o $@

../patterns/imports/seed.txt: ../patterns/pattern-merged.owl
	$(ROBOT) query -f csv -i $< --query ../sparql/terms.sparql $@
	
../patterns/imports/seed_sorted.txt: ../patterns/imports/seed.txt
	cat ../patterns/imports/seed.txt | sort | uniq > $@

PATTERN_IMPORTS = pato ro uberon go cl chebi mpath nbo
PATTERN_IMPORTS_OWL = $(patsubst %, ../patterns/imports/%_import.owl, $(PATTERN_IMPORTS))

../patterns/imports/%_import.owl: mirror/%.owl ../patterns/imports/seed_sorted.txt
	if [ $(MIR) = true ] && [ $(IMP) = true ]; then $(ROBOT) extract -i $< -T ../patterns/imports/seed_sorted.txt --method BOT -O mirror/$*.owl annotate --ontology-iri $(ONTBASE)/patterns/imports/$*_import.owl -o $@; fi

mirror/uberon-bridge-to-caro.owl:
	if [ $(MIR) = true ] && [ $(IMP) = true ]; then $(ROBOT) convert -I http://purl.obolibrary.org/obo/uberon/bridge/uberon-bridge-to-caro.owl -o $@.tmp.owl && mv $@.tmp.owl $@; fi
.PRECIOUS: mirror/uberon-bridge-to-caro.owl


# unmerge -i components/pattern-ontology-remove-axioms.owl This step was previously
# used to remove axioms from the pattern ontology, but is no longer needed
../patterns/pattern-with-imports.owl: ../patterns/pattern-merged.owl $(PATTERN_IMPORTS_OWL)
	$(ROBOT) merge $(addprefix -i , $^) -o $@

../patterns/pattern.owl: ../patterns/pattern-with-imports.owl
	$(ROBOT) merge -i ../patterns/pattern-with-imports.owl remove --term http://www.w3.org/2002/07/owl#Nothing reason reduce annotate --ontology-iri $(ONTBASE)/patterns/pattern.owl -o $@

../patterns/pattern-simple.owl: ../patterns/pattern.owl
	$(ROBOT) merge -i ../patterns/pattern.owl \
	filter --select "<http://purl.obolibrary.org/obo/upheno/patterns*>" --select "self annotations" --signature true --trim true -o ../patterns/pattern-simple.owl

# dosdp-tools takes filler labels from this ontology rather than $(EDIT_PREPROCESSED), so
# ambiguous filler labels can be fixed in generated labels and definitions without
# touching the filler itself in the release (#972). Overrides live in
# $(TEMPLATEDIR)/dosdp-label-overrides.tsv: the filler's annotations are replaced by the
# new label, with the old label kept as an exact synonym. Plain ROBOT, no SPARQL: loading
# the preprocessed file into Jena runs out of memory in CI.
DOSDP_LABEL_ONTOLOGY = $(TMPDIR)/upheno-preprocess-dosdp-labels.owl
DOSDP_LABEL_OVERRIDES = $(TEMPLATEDIR)/dosdp-label-overrides.tsv

$(TMPDIR)/dosdp-label-override-terms.txt: $(DOSDP_LABEL_OVERRIDES) | $(TMPDIR)
	tail -n +3 $< | cut -f1 > $@

$(DOSDP_LABEL_ONTOLOGY): $(EDIT_PREPROCESSED) $(DOSDP_LABEL_OVERRIDES) $(TMPDIR)/dosdp-label-override-terms.txt
	$(ROBOT) remove -i $(EDIT_PREPROCESSED) --term-file $(TMPDIR)/dosdp-label-override-terms.txt \
		--select self --axioms annotation --signature true \
		template --template $(DOSDP_LABEL_OVERRIDES) --merge-after \
		convert -f ofn -o $@

$(DOSDP_OWL_FILES_DEFAULT): $(DOSDP_LABEL_ONTOLOGY) $(DOSDP_TSV_FILES_DEFAULT) $(ALL_PATTERN_FILES)
	if [ "${DOSDP_PATTERN_NAMES_DEFAULT}" ]; then $(DOSDPT) generate --catalog=$(CATALOG) \
    --infile=$(PATTERNDIR)/data/default/ --template=$(PATTERNDIR)/dosdp-patterns --batch-patterns="$(DOSDP_PATTERN_NAMES_DEFAULT)" \
    --ontology=$(DOSDP_LABEL_ONTOLOGY) --obo-prefixes=true --outfile=$(PATTERNDIR)/data/default; fi

$(DOSDP_OWL_FILES_AUTOMATIC): $(DOSDP_LABEL_ONTOLOGY) $(DOSDP_TSV_FILES_AUTOMATIC) $(ALL_PATTERN_FILES)
	if [ "${DOSDP_PATTERN_NAMES_AUTOMATIC}" ]; then $(DOSDPT) generate --catalog=$(CATALOG) \
    --infile=$(PATTERNDIR)/data/automatic --template=$(PATTERNDIR)/dosdp-patterns/ --batch-patterns="$(DOSDP_PATTERN_NAMES_AUTOMATIC)" \
    --ontology=$(DOSDP_LABEL_ONTOLOGY) --obo-prefixes=true --outfile=$(PATTERNDIR)/data/automatic; fi

../patterns/dosdp-patterns/README.md: .FORCE
	python ../scripts/patterns_create_overview.py "../patterns/dosdp-patterns|../patterns/dosdp-dev" $@

.PHONY: pattern_ontology
pattern_ontology: ../patterns/pattern-simple.owl

.PHONY: pattern_readmes
pattern_readmes: ../patterns/dosdp-patterns/README.md

.PHONY: upheno_test
test: $(TMPDIR)/pattern_schema_checks_dev ../patterns/pattern-simple.owl

# The phenotype root check needs the inferred hierarchy: pattern classes only carry
# equivalence axioms, so on the asserted edit file nearly every class fails (#1011).
# reason_test keeps its reasoned output so the check does not reason a second time.
EDIT_REASONED = $(TMPDIR)/$(ONT)-preprocess-reasoned.owl

$(EDIT_REASONED): $(EDIT_PREPROCESSED)
	$(ROBOT) reason --input $< --reasoner $(REASONER) --equivalent-classes-allowed all \
		--exclude-tautologies structural --output $@

reason_test: $(EDIT_REASONED)
	echo "Reasoning $(EDIT_PREPROCESSED) succeeded."

.PHONY: phenotype_root_test
phenotype_root_test: $(EDIT_REASONED) | $(REPORTDIR)
	$(ROBOT) verify -i $< --queries ../sparql/upheno-no-phenotype-root-violation.sparql -O $(REPORTDIR)

test: phenotype_root_test
