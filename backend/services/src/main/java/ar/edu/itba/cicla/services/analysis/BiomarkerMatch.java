package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;

record BiomarkerMatch(BiomarkerDefinition biomarker, String normalizedUnit, String unitKey) {}
