package ar.edu.itba.cicla.webapp;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication(scanBasePackages = "ar.edu.itba.cicla", exclude = org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration.class)
public class CiclaBackendApplication {

    public static void main(String[] args) {
        SpringApplication.run(CiclaBackendApplication.class, args);
    }
}
