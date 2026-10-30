package ar.edu.itba.cicla.services.history;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.interfaces.history.MedicalHistoryService;
import ar.edu.itba.cicla.interfaces.history.StudyPageService;
import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.PlotEligibility;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryOverview;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import ar.edu.itba.cicla.model.symptom.SymptomText;
import ar.edu.itba.cicla.services.analysis.BiomarkerMeasurementEvaluator;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MedicalHistoryServiceImpl implements MedicalHistoryService {
    private static final int RECENT_MENSTRUATIONS = 3;
    private final ContraceptiveService contraceptives;
    private final PeriodDao periods;
    private final SymptomDao symptoms;
    private final BloodAnalysisDao analyses;
    private final OtherStudyDao otherStudies;
    private final BiomarkerCatalogDao biomarkerCatalog;
    private final StudyPageService studyPages;

    public MedicalHistoryServiceImpl(ContraceptiveService contraceptives, PeriodDao periods,
                                     SymptomDao symptoms, BloodAnalysisDao analyses,
                                     OtherStudyDao otherStudies,
                                     BiomarkerCatalogDao biomarkerCatalog,
                                     StudyPageService studyPages) {
        this.contraceptives = contraceptives;
        this.periods = periods;
        this.symptoms = symptoms;
        this.analyses = analyses;
        this.otherStudies = otherStudies;
        this.biomarkerCatalog = biomarkerCatalog;
        this.studyPages = studyPages;
    }

    @Override
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public MedicalHistoryOverview overview(long patientId, MedicalHistoryQuery query) {
        if (patientId <= 0) throw new IllegalArgumentException("patientId must be positive");
        var recent = periods.findRecentForHistory(patientId, query, RECENT_MENSTRUATIONS);
        var records = symptoms.findForPeriods(patientId, recent.stream().map(p -> p.id()).toList());
        var page = studyPages.get(patientId, query, 3, null);
        return new MedicalHistoryOverview(contraceptives.current(patientId).orElse(null),
                recent.stream().map(p -> menstruation(p, records)).toList(),
                measurementSummaries(analyses.findHistoryMeasurements(patientId, query)),
                page.items(), page.total(), page.pendingCount());
    }

    @Override
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public MedicalHistory get(long patientId, MedicalHistoryQuery query) {
        if (patientId <= 0) throw new IllegalArgumentException("patientId must be positive");
        var recentPeriods = periods.findRecentForHistory(patientId, query, RECENT_MENSTRUATIONS);
        var symptomRecords = symptoms.findForPeriods(patientId,
                recentPeriods.stream().map(ar.edu.itba.cicla.model.period.MenstrualPeriod::id).toList());
        var menstruations = recentPeriods.stream()
                .map(period -> menstruation(period, symptomRecords)).toList();

        var confirmed = analyses.findConfirmedForHistory(patientId, query);
        var studies = new ArrayList<MedicalHistory.Study>();
        confirmed.stream()
                .filter(ignored -> query.includes(MedicalHistoryCategory.BLOOD_ANALYSIS))
                .map(MedicalHistory.Study::bloodAnalysis).forEach(studies::add);
        otherStudies.findForHistory(patientId, query).stream()
                .map(MedicalHistory.Study::otherStudy).forEach(studies::add);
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

    private List<MedicalHistory.Biomarker> biomarkers(List<BloodAnalysis> analyses) {
        var measurements = new ArrayList<BiomarkerMeasurement>();
        for (var analysis : analyses.stream().sorted(Comparator.comparing(BloodAnalysis::analysisDate)
                .thenComparing(BloodAnalysis::id)).toList()) {
            for (var result : analysis.results()) if (result.association().status() == AssociationStatus.MATCHED)
                measurements.add(new BiomarkerMeasurement(analysis.analysisDate(), result, analysis.document()));
        }
        return measurementSummaries(measurements);
    }

    private List<MedicalHistory.Biomarker> measurementSummaries(List<BiomarkerMeasurement> measurements) {
        Map<String, List<BiomarkerMeasurement>> grouped = new LinkedHashMap<>();
        for (var measurement : measurements) grouped.computeIfAbsent(measurement.result().biomarkerCode(),
                ignored -> new ArrayList<>()).add(measurement);
        var definitions = biomarkerCatalog.findByCodes(grouped.keySet());
        return grouped.entrySet().stream().map(entry -> {
            var values = entry.getValue();
            var latest = values.getLast();
            String name = latest.result().originalName() == null || latest.result().originalName().isBlank()
                    ? entry.getKey() : latest.result().originalName().trim();
            Optional<BiomarkerDefinition> definition = Optional.ofNullable(definitions.get(entry.getKey()))
                    .filter(BiomarkerDefinition::active);
            var evaluated = definition.map(value -> values.stream()
                    .map(measurement -> BiomarkerMeasurementEvaluator.evaluate(value, measurement))
                    .toList()).orElseGet(List::of);
            var latestSeries = evaluated.isEmpty() ? null : evaluated.getLast().plot().seriesKey();
            var trend = latestSeries == null ? List.<Double>of() : evaluated.stream()
                    .filter(measurement -> measurement.plot().eligibility() == PlotEligibility.ELIGIBLE)
                    .filter(measurement -> latestSeries.equals(measurement.plot().seriesKey()))
                    .map(measurement -> measurement.numericValue().doubleValue())
                    .toList();
            return new MedicalHistory.Biomarker(entry.getKey(), name, values.size(),
                    latest.analysisDate(), latest.result(), trend);
        }).sorted(Comparator.comparing(MedicalHistory.Biomarker::latestDate).reversed()
                .thenComparing(biomarker -> biomarker.name().toLowerCase())
                .thenComparing(MedicalHistory.Biomarker::code)).toList();
    }

}
