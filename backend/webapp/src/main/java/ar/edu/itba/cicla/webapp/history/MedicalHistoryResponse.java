package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.webapp.analysis.BloodAnalysisResponse;
import ar.edu.itba.cicla.webapp.contraception.ContraceptiveSelectionResponse;
import ar.edu.itba.cicla.webapp.period.PeriodResponse;
import ar.edu.itba.cicla.webapp.study.OtherStudyResponse;
import ar.edu.itba.cicla.webapp.symptom.SymptomResponse;
import java.time.LocalDate;
import java.util.List;

public record MedicalHistoryResponse(ContraceptiveSelectionResponse currentContraceptive,
                                     List<MenstruationResponse> menstruations,
                                     List<StudyResponse> studies,
                                     List<BiomarkerResponse> biomarkers) {
    public static MedicalHistoryResponse from(MedicalHistory history) {
        return new MedicalHistoryResponse(
                history.currentContraceptive() == null ? null
                        : ContraceptiveSelectionResponse.from(history.currentContraceptive()),
                history.menstruations().stream().map(MenstruationResponse::from).toList(),
                history.studies().stream().map(StudyResponse::from).toList(),
                history.biomarkers().stream().map(BiomarkerResponse::from).toList());
    }

    public record MenstruationResponse(PeriodResponse period, List<SymptomResponse> symptoms,
                                       List<FrequencyResponse> frequencies) {
        static MenstruationResponse from(MedicalHistory.Menstruation menstruation) {
            return new MenstruationResponse(PeriodResponse.from(menstruation.period()),
                    menstruation.symptoms().stream().map(SymptomResponse::from).toList(),
                    menstruation.frequencies().stream()
                            .map(frequency -> new FrequencyResponse(frequency.symptom(), frequency.days()))
                            .toList());
        }
    }

    public record FrequencyResponse(String symptom, int days) {}

    public record StudyResponse(String type, LocalDate date, BloodAnalysisResponse analysis,
                                OtherStudyResponse otherStudy) {
        static StudyResponse from(MedicalHistory.Study study) {
            return new StudyResponse(study.type().name(), study.date(),
                    study.analysis() == null ? null : BloodAnalysisResponse.from(study.analysis()),
                    study.otherStudy() == null ? null : OtherStudyResponse.from(study.otherStudy()));
        }
    }

    public record BiomarkerResponse(String code, String name, int count, LocalDate latestDate,
                                    BloodAnalysisResponse.ResultResponse latest, List<Double> trend) {
        static BiomarkerResponse from(MedicalHistory.Biomarker biomarker) {
            return new BiomarkerResponse(biomarker.code(), biomarker.name(), biomarker.count(),
                    biomarker.latestDate(), BloodAnalysisResponse.ResultResponse.from(biomarker.latest()),
                    biomarker.trend());
        }
    }
}
