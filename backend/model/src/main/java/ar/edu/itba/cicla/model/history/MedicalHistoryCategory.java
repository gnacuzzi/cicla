package ar.edu.itba.cicla.model.history;

import ar.edu.itba.cicla.model.study.StudyCategory;

public enum MedicalHistoryCategory {
    BLOOD_ANALYSIS(null),
    ULTRASOUND(StudyCategory.ULTRASOUND),
    MAMMOGRAPHY(StudyCategory.MAMMOGRAPHY),
    PAP_SMEAR(StudyCategory.PAP_SMEAR),
    COLPOSCOPY(StudyCategory.COLPOSCOPY),
    MRI(StudyCategory.MRI),
    CT_SCAN(StudyCategory.CT_SCAN),
    X_RAY(StudyCategory.X_RAY),
    OTHER(StudyCategory.OTHER);

    private final StudyCategory studyCategory;

    MedicalHistoryCategory(StudyCategory studyCategory) {
        this.studyCategory = studyCategory;
    }

    public StudyCategory studyCategory() {
        return studyCategory;
    }
}
