package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.model.study.StudyCategory;
import java.time.LocalDate;

public record UpdateOtherStudyRequest(String name, LocalDate studyDate, StudyCategory category) {}
