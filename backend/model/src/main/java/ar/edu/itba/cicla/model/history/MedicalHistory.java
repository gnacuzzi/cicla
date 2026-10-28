package ar.edu.itba.cicla.model.history;

import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;

public record MedicalHistory(ContraceptiveSelection currentContraceptive,
                             List<Menstruation> menstruations,
                             List<Study> studies,
                             List<Biomarker> biomarkers) {
    public MedicalHistory {
        menstruations = List.copyOf(menstruations);
        studies = List.copyOf(studies);
        biomarkers = List.copyOf(biomarkers);
    }

    public record Menstruation(MenstrualPeriod period, List<SymptomRecord> symptoms,
                               List<SymptomFrequency> frequencies) {
        public Menstruation {
            symptoms = List.copyOf(symptoms);
            frequencies = List.copyOf(frequencies);
        }
    }

    public record Study(Type type, LocalDate date, BloodAnalysis analysis, OtherStudy otherStudy) {
        public enum Type { BLOOD_ANALYSIS, OTHER_STUDY }

        public static Study bloodAnalysis(BloodAnalysis analysis) {
            return new Study(Type.BLOOD_ANALYSIS, analysis.analysisDate(), analysis, null);
        }

        public static Study otherStudy(OtherStudy study) {
            return new Study(Type.OTHER_STUDY, study.studyDate(), null, study);
        }
    }

    public record Biomarker(String code, String name, int count, LocalDate latestDate,
                            AnalysisResult latest, List<Double> trend) {
        public Biomarker {
            trend = List.copyOf(trend);
        }
    }
}
