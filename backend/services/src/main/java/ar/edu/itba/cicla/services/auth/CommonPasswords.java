package ar.edu.itba.cicla.services.auth;


import java.util.Locale;
import java.util.Set;

/** Small local blocklist; does not claim to detect all breached passwords. */
final class CommonPasswords {
    private static final Set<String> BLOCKED = Set.of(
            "12345678", "123456789", "1234567890", "12345678910", "11111111", "00000000",
            "87654321", "11223344", "password", "password1", "password123", "password123!",
            "password!", "p@ssword", "p@ssw0rd", "p@ssw0rd!", "qwertyui", "qwertyuiop",
            "qwerty123", "qwerty123!", "asdfghjk", "asdfghjkl", "abcdefgh", "abc12345",
            "abc123456", "iloveyou", "letmein123", "welcome1", "welcome123", "admin123",
            "admin1234", "changeme", "contraseña", "contrasena", "contrasena123",
            "contraseña123", "cicla123", "cicla1234", "cicla2026");

    private CommonPasswords() {}

    static boolean contains(String password) {
        // Normalize for screening only: hashing still uses the exact entered password.
        return BLOCKED.contains(password.strip().toLowerCase(Locale.ROOT));
    }
}
