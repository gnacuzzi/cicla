package ar.edu.itba.cicla.services.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveDao;
import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import ar.edu.itba.cicla.model.contraception.ContraceptiveValidationException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class ContraceptiveServiceImpl implements ContraceptiveService {
    private final ContraceptiveDao dao;

    public ContraceptiveServiceImpl(ContraceptiveDao dao) {
        this.dao = dao;
    }

    @Override
    public List<ContraceptiveMethod> methods() {
        return dao.findAllActiveMethods();
    }

    @Override
    public Optional<ContraceptiveSelection> current(long patientId) {
        requirePatientId(patientId);
        return dao.findCurrent(patientId);
    }

    @Override
    public List<ContraceptiveSelection> history(long patientId) {
        requirePatientId(patientId);
        return dao.findHistory(patientId);
    }

    @Override
    @Transactional
    public Optional<ContraceptiveSelection> select(long patientId, String methodCode, String methodName) {
        requirePatientId(patientId);
        String code = normalize(methodCode);
        if (code != null) code = code.toUpperCase(Locale.ROOT);
        String name = normalize(methodName);
        Map<String, String> errors = new LinkedHashMap<>();
        if (code == null) {
            errors.put("methodCode", "Elegí un método anticonceptivo.");
        } else if (!code.matches("[A-Z][A-Z0-9_]{0,39}")) {
            errors.put("methodCode", "Elegí una opción válida de la lista.");
        }
        if ("OTHER".equals(code) && name == null) {
            errors.put("methodName", "Completá el nombre del método.");
        } else if ("NONE".equals(code) && name != null) {
            errors.put("methodName", "No corresponde un nombre si no usás anticonceptivos.");
        } else if (name != null) {
            if (name.codePointCount(0, name.length()) > ValidationLimits.CONTRACEPTIVE_METHOD_NAME_MAX_LENGTH) {
                errors.put("methodName", "El nombre no puede superar los 100 caracteres.");
            } else if (name.codePoints().anyMatch(Character::isISOControl)) {
                errors.put("methodName", "El nombre contiene caracteres no válidos.");
            }
        }
        if (!errors.isEmpty()) throw new ContraceptiveValidationException(errors);
        var method = dao.findMethodByCode(code);
        if (method.isEmpty() || !method.get().active()) {
            throw new ContraceptiveValidationException(Map.of("methodCode", "Este método no está disponible."));
        }
        return dao.replaceCurrent(patientId, code, name);
    }

    private static void requirePatientId(long patientId) {
        if (patientId <= 0) throw new IllegalArgumentException("Patient id must be positive");
    }

    private static String normalize(String text) {
        if (text == null) return null;
        String normalized = text.replaceAll("(?U)\\s+", " ").strip();
        return normalized.isEmpty() ? null : normalized;
    }
}
