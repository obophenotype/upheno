# Repository structure

The main kinds of files in the repository:

1. Release files
2. Imports
3. [Components](#components)

## Release files

Release file are the file that are considered part of the official ontology release and to be used by the community. A detailed description of the release artefacts can be found [here](https://github.com/INCATools/ontology-development-kit/blob/master/docs/ReleaseArtefacts.md).

## Imports

Imports are subsets of external ontologies that contain terms and axioms you would like to reuse in your ontology. These are considered "external", like dependencies in software development, and are not included in your "base" product, which is the [release artefact](https://github.com/INCATools/ontology-development-kit/blob/master/docs/ReleaseArtefacts.md) which contains only those axioms that you personally maintain.

These are the current imports in UPHENO

| Import | URL | Type |
| ------ | --- | ---- |
| bfo | http://purl.obolibrary.org/obo/bfo.owl | slme |
| omo | http://purl.obolibrary.org/obo/omo.owl | slme |
| nbo | http://purl.obolibrary.org/obo/nbo.owl | slme |
| oba | http://purl.obolibrary.org/obo/oba.owl | slme |
| pr | https://raw.githubusercontent.com/obophenotype/pro_obo_slim/master/pr_slim.owl | slme |
| go | http://purl.obolibrary.org/obo/go.owl | slme |
| uberon | http://purl.obolibrary.org/obo/uberon.owl | slme |
| bspo | http://purl.obolibrary.org/obo/bspo.owl | slme |
| ro | http://purl.obolibrary.org/obo/ro.owl | slme |
| chebi | http://purl.obolibrary.org/obo/upheno/chebi_slim.owl | slme |
| hsapdv | http://purl.obolibrary.org/obo/hsapdv.owl | slme |
| pato | http://purl.obolibrary.org/obo/pato.owl | slme |
| cl | http://purl.obolibrary.org/obo/cl.owl | slme |
| mpath | http://purl.obolibrary.org/obo/mpath.owl | slme |
| mp | http://purl.obolibrary.org/obo/mp.owl | slme |
| hp | http://purl.obolibrary.org/obo/hp.owl | slme |
| dpo | http://purl.obolibrary.org/obo/dpo.owl | slme |
| wbphenotype | http://purl.obolibrary.org/obo/wbphenotype.owl | slme |
| ddpheno | http://purl.obolibrary.org/obo/ddpheno.owl | slme |
| zp | http://purl.obolibrary.org/obo/zp.owl | slme |
| xpo | http://purl.obolibrary.org/obo/xpo.owl | slme |
| planp | http://purl.obolibrary.org/obo/planp.owl | slme |
| fypo | http://purl.obolibrary.org/obo/fypo.owl | slme |
| phipo | http://purl.obolibrary.org/obo/phipo.owl | slme |
| mgpo | https://raw.githubusercontent.com/monarch-initiative/glyco-phenotype-ontology/master/mgpo-full.owl | slme |
| apo | http://purl.obolibrary.org/obo/apo.owl | slme |
## Components

Components, in contrast to imports, are considered full members of the ontology. This means that any axiom in a component is also included in the ontology base - which means it is considered _native_ to the ontology. While this sounds complicated, consider this: conceptually, no component should be part of more than one ontology. If that seems to be the case, we are most likely talking about an import. Components are often not needed for ontologies, but there are some use cases:

1. There is an automated process that generates and re-generates a part of the ontology
2. A part of the ontology is managed in ROBOT templates
3. The expressivity of the component is higher than the format of the edit file. For example, people still choose to manage their ontology in OBO format (they should not) missing out on a lot of owl features. They may choose to manage logic that is beyond OBO in a specific OWL component.

These are the components in UPHENO

| Filename | URL |
| -------- | --- |
| upheno-relations.owl | None |
| upheno-special-inference-rules.owl | None |
| upheno-deprecated.owl | None |
| upheno-axiom-injections.owl | None |
| upheno-top.owl | None |
| upheno-alignments.owl | None |
| upheno-manual-curation.owl | None |
| upheno-bridge.owl | None |
| upheno-mappings.owl | None |
