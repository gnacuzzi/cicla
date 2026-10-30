package ar.edu.itba.cicla.services.history;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.interfaces.history.MedicalHistoryService;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import ar.edu.itba.cicla.model.symptom.SymptomText;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MedicalHistoryServiceImpl implements MedicalHistoryService {
    private static final int RECENT_MENSTRUATIONS = 3;
    private final ContraceptiveService contraceptives;
    private final PeriodService periods;
    private final SymptomService symptoms;
    private final BloodAnalysisService analyses;
    private final OtherStudyService otherStudies;

    public MedicalHistoryServiceImpl(ContraceptiveService contraceptives, PeriodService periods,
                                     SymptomService symptoms, BloodAnalysisService analyses,
                                     OtherStudyService otherStudies) {
        this.contraceptives = contraceptives;
        this.periods = periods;
        this.symptoms = symptoms;
        this.analyses = analyses;
        this.otherStudies = otherStudies;
    }

    @Override
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public MedicalHistory get(long patientId, MedicalHistoryQuery query) {
        var symptomRecords = symptoms.list(patientId, null);
        var menstruations = periods.list(patientId).stream()
                .filter(period -> query.overlaps(period.startDate(), period.endDate()))
                .sorted(Comparator.comparing(ar.edu.itba.cicla.model.period.MenstrualPeriod::startDate)
                        .reversed().thenComparing(
                                ar.edu.itba.cicla.model.period.MenstrualPeriod::id,
                                Comparator.reverseOrder()))
                .limit(RECENT_MENSTRUATIONS)
                .map(period -> menstruation(period, symptomRecords))
                .toList();

        var confirmed = analyses.listConfirmed(patientId).stream()
                .filter(analysis -> query.includes(analysis.analysisDate()))
                .toList();
        var studies = new ArrayList<MedicalHistory.Study>();
        confirmed.stream()
                .filter(ignored -> query.includes(MedicalHistoryCategory.BLOOD_ANALYSIS))
                .map(MedicalHistory.Study::bloodAnalysis).forEach(studies::add);
        otherStudies.findByPatientId(patientId).stream()
                .filter(study -> query.includes(study.studyDate()))
                .filter(study -> query.categories().isEmpty()
                        || category(study) != null && query.includes(category(study)))
                .map(MedicalHistory.Study::otherStudy)
                .forEach(studies::add);
        studies.sort(Comparator.comparing(MedicalHistory.Study::date,
                        Comparator.nullsLast(Comparator.reverseOrder()))
                .thenComparing(MedicalHistory.Study::type)
                .thenComparing(study -> study.type() == MedicalHistory.Study.Type.BLOOD_ANALYSIS
                        ? -study.analysis().id() : -study.otherStudy().id()));

        return new MedicalHistory(contraceptives.current(patientId).orElse(null), menstruations,
                studies, biomarkers(confirmed));
    }

    private static MedicalHistory.Menstruation menstruation(
            ar.edu.itba.cicla.model.period.MenstrualPeriod period, List<SymptomRecord> symptoms) {
        var matching = symptoms.stream()
                .filter(symptom -> !symptom.date().isBefore(period.startDate())
                        && !symptom.date().isAfter(period.endDate()))
                .toList();
        Map<String, Set<LocalDate>> days = new HashMap<>();
        Map<String, String> labels = new HashMap<>();
        for (var symptom : matching) {
            String key = SymptomText.key(symptom.symptom());
            labels.putIfAbsent(key, SymptomText.normalize(symptom.symptom()));
            days.computeIfAbsent(key, ignored -> new HashSet<>()).add(symptom.date());
        }
        var frequencies = days.entrySet().stream()
                .map(entry -> new SymptomFrequency(labels.get(entry.getKey()), entry.getValue().size()))
                .sorted(Comparator.comparingInt(SymptomFrequency::days).reversed()
                        .thenComparing(frequency -> SymptomText.key(frequency.symptom())))
                .toList();
        return new MedicalHistory.Menstruation(period, matching, frequencies);
    }

    private static List<MedicalHistory.Biomarker> biomarkers(List<BloodAnalysis> analyses) {
        Map<String, List<Measurement>> grouped = new LinkedHashMap<>();
        for (var analysis : analyses.stream()
                .sorted(Comparator.comparing(BloodAnalysis::analysisDate)
                        .thenComparing(BloodAnalysis::id)).toList()) {
            for (var result : analysis.results()) {
                if (result.association().status() == AssociationStatus.MATCHED) {
                    grouped.computeIfAbsent(result.biomarkerCode(), ignored -> new ArrayList<>())
                            .add(new Measurement(analysis.analysisDate(), result));
                }
            }
        }
        return grouped.entrySet().stream().map(entry -> {
            var measurements = entry.getValue();
            var latest = measurements.getLast();
            String name = latest.result().originalName() == null
                    || latest.result().originalName().isBlank()
                    ? entry.getKey() : latest.result().originalName().trim();
            var trend = measurements.stream()
                    .map(Measurement::result)
                    .filter(result -> Objects.equals(result.unit(), latest.result().unit()))
                    .map(MedicalHistoryServiceImpl::numericValue)
                    .filter(Objects::nonNull)
                    .toList();
            return new MedicalHistory.Biomarker(entry.getKey(), name, measurements.size(),
                    latest.date(), latest.result(), trend);
        }).sorted(Comparator.comparing(MedicalHistory.Biomarker::latestDate).reversed()
                .thenComparing(biomarker -> biomarker.name().toLowerCase())
                .thenComparing(MedicalHistory.Biomarker::code)).toList();
    }

    private static Double numericValue(AnalysisResult result) {
        if (result.valueType() != AnalysisValueType.NUMERIC || result.value() == null) return null;
        try {
            return Double.valueOf(result.value().trim().replace(',', '.'));
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    private static MedicalHistoryCategory category(OtherStudy study) {
        if (study.category() == null) return null;
        return java.util.Arrays.stream(MedicalHistoryCategory.values())
                .filter(category -> category.studyCategory() == study.category())
                .findFirst().orElse(null);
    }

    private record Measurement(LocalDate date, AnalysisResult result) {}
}
