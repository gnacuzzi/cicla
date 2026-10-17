package ar.edu.itba.cicla.model.analysis;

import java.util.List;

public record BiomarkerDefinition(String code, String displayName,
                                  String terminologySystem, String loincCode,
                                  String loincVersion, String loincName,
                                  String property, String system, String scale,
                                  String method, boolean active,
                                  List<String> aliases, List<BiomarkerUnit> units) {
    public BiomarkerDefinition {
        aliases = List.copyOf(aliases);
        units = List.copyOf(units);
    }
}
