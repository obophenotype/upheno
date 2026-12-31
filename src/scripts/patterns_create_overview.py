#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Created on Mon Oct 8 14:24:37 2018

@author: Nicolas Matentzoglu
"""

import os, sys
import yaml
import re
import pandas as pd


### Configuration

pattern_dirs = sys.argv[1]
md_file = sys.argv[2]

# Config and pattern matches are read from this checkout, links point at the same files on master.
repo_dir = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
gh_base = "https://github.com/obophenotype/upheno/blob/master/"
config_file = os.path.join(repo_dir, "src/curation/upheno-config.yaml")
pattern_matches_dir = os.path.join(repo_dir, "src/curation/pattern-matches")
pattern_matches_location_gh = gh_base + "src/curation/pattern-matches"
with open(config_file) as cf:
    config = yaml.load(cf, Loader=yaml.FullLoader)

phenotype_ontologies = config.get("species_modules")

lines = []

lines.append("# Pattern directory")
lines.append("This is a listing of all the patterns hosted as part of this directory")
lines.append("")

for pattern_dir in pattern_dirs.split("|"):
    lines.append("## Patterns in {}".format(os.path.basename(pattern_dir)))
    files = os.listdir(pattern_dir)
    files.sort()

    for filename in files:
        if filename.endswith(".yaml"):
            f_path = os.path.join(pattern_dir,filename)
            f = open(f_path)
            try:
                y = yaml.load(f, Loader=yaml.FullLoader)
                fn = os.path.basename(filename)
                splitted = " ".join(re.sub('([A-Z][a-z]+)', r' \1', re.sub('([A-Z]+)', r' \1', fn)).split()).replace(".yaml","")
                splitted = splitted.lower().capitalize()
                variables = ""
                classes = ""
                contributors = ""


                for v in y['vars']:
                    vs = re.sub("[^0-9a-zA-Z _]", "", y['vars'][v])
                    vsv = re.sub("[']", "", y['vars'][v])
                    variables = variables+vs+" ("+y['classes'][vsv]+"), "
                
                for v in y['classes']:
                    cid = y['classes'][v]
                    classes = classes+cid+", "
                
                if 'contributors' in y:    
                    for v in y['contributors']:
                        contributors = contributors+"["+re.sub("https[:][/][/]orcid[.]org[/]","",v)+"]("+v+"), "
                
                examples = []
                tsv = fn.replace(".yaml",".tsv")
                for o in phenotype_ontologies:
                    matches_file = os.path.join(pattern_matches_dir, o, tsv)
                    ghurl = "{}/{}/{}".format(pattern_matches_location_gh,o,tsv)
                    try:
                        df=pd.read_csv(matches_file,sep="\t")
                        if not df.empty:
                            examples.append('[{}]({})'.format(o,ghurl))
                    except Exception as e:
                        pass

                lines.append("### "+splitted)
                lines.append("*" + y['description']+"*")
                lines.append("")
                lines.append("| Attribute | Info |")
                lines.append("|----------|----------|")
                # Link the IRI to the YAML on GitHub: some pattern IRIs do not resolve (#1018).
                gh_pattern_url = gh_base + os.path.relpath(os.path.abspath(f_path), repo_dir)
                lines.append("| IRI | [{}]({}) |".format(y['pattern_iri'], gh_pattern_url))
                lines.append("| Name | " + y['pattern_name'] + " |")
                lines.append("| Classes | "+classes+" |")
                lines.append("| Variables | "+variables+" |")
                lines.append("| Contributors | "+contributors+" |")
                lines.append("| Examples | "+' '.join(examples)+" |")
                lines.append("")

            except yaml.YAMLError as exc:
                print(exc)

with open(md_file, 'w') as f:
    for item in lines:
        f.write("%s\n" % item)

