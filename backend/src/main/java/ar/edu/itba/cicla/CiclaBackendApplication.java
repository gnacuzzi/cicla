package ar.edu.itba.cicla;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication(exclude = org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration.class)
public class CiclaBackendApplication {

    public static void main(String[] args) {
        SpringApplication.run(CiclaBackendApplication.class, args);
    }
}
