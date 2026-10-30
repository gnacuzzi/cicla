package ar.edu.itba.cicla.services.history;

import ar.edu.itba.cicla.interfaces.history.StudyPageDao;
import ar.edu.itba.cicla.interfaces.history.StudyPageService;
import ar.edu.itba.cicla.model.history.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDate;
import java.util.Base64;
import java.util.HexFormat;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class StudyPageServiceImpl implements StudyPageService {
    private final StudyPageDao dao;
    public StudyPageServiceImpl(StudyPageDao dao) { this.dao = dao; }

    @Override
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public StudyPage get(long patientId, MedicalHistoryQuery query, int limit, String cursor) {
        if (patientId <= 0 || limit < 1 || limit > 100) throw new IllegalArgumentException("Invalid page size");
        String scope = scope(patientId, query);
        StudyPosition after = null;
        StudyBounds bounds;
        if (cursor == null) bounds = dao.bounds(patientId);
        else {
            try {
                if (!cursor.matches("[A-Za-z0-9_-]{1,512}")) throw new IllegalArgumentException();
                String[] parts = new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8).split("\\|", -1);
                if (parts.length != 7 || !parts[0].equals("1") || !parts[1].equals(scope)) throw new IllegalArgumentException();
                bounds = new StudyBounds(positiveOrZero(parts[2]), positiveOrZero(parts[3]), 0);
                after = new StudyPosition(parts[4].equals("~") ? null : LocalDate.parse(parts[4]),
                        MedicalHistory.Study.Type.valueOf(parts[5]), positiveOrZero(parts[6]));
                if (after.id() <= 0 || after.id() > (after.type() == MedicalHistory.Study.Type.BLOOD_ANALYSIS
                        ? bounds.analysisId() : bounds.otherStudyId())) throw new IllegalArgumentException();
            } catch (IllegalArgumentException | java.time.DateTimeException exception) { throw new IllegalArgumentException("Invalid study cursor"); }
            bounds = new StudyBounds(bounds.analysisId(), bounds.otherStudyId(), dao.bounds(patientId).pendingCount());
        }
        var loaded = dao.list(patientId, query, bounds, after, limit + 1);
        var items = loaded.subList(0, Math.min(limit, loaded.size()));
        String next = null;
        if (loaded.size() > limit) {
            var last = items.getLast();
            String value = "1|" + scope + "|" + bounds.analysisId() + "|" + bounds.otherStudyId() + "|"
                    + (last.date() == null ? "~" : last.date()) + "|" + last.type() + "|" + last.id();
            next = Base64.getUrlEncoder().withoutPadding().encodeToString(value.getBytes(StandardCharsets.UTF_8));
        }
        // Total belongs to this filtered insertion window, not to the number loaded on the phone.
        return new StudyPage(items, dao.count(patientId, query, bounds), next, bounds.pendingCount());
    }

    private static long positiveOrZero(String value) {
        if (!value.matches("[0-9]{1,19}")) throw new IllegalArgumentException();
        return Long.parseLong(value);
    }

    private static String scope(long patientId, MedicalHistoryQuery query) {
        String value = patientId + ":" + query.from() + ":" + query.to() + ":" +
                query.categories().stream().map(Enum::name).sorted().toList();
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException exception) { throw new IllegalStateException(exception); }
    }
}
