# Informes de laboratorio sintéticos

PDFs de prueba para la carga y la extracción de análisis de sangre. **Todos los datos son
inventados**: paciente, profesional, documento, protocolo, fechas y valores. Ningún archivo de
esta carpeta proviene de una persona real.

Copian el formato de los informes de un laboratorio real para que el extractor enfrente los
mismos casos:

- valor en negrita y levemente desplazado respecto del nombre;
- en determinaciones destacadas, el rango comienza por encima del nombre;
- rangos de varias líneas, a veces cortados (`100 -` / `129`);
- valores como `< 15,0`, `Mayor de 90`, `No reactivo` o `< 2 /uL`;
- filas sin unidad o sin rango y nombres partidos en dos líneas;
- filas "Resultado:" cuyo nombre está en el título anterior;
- cabecera repetida en cada página con fecha de ingreso y fecha de nacimiento;
- encriptación con contraseña de propietario: se abren sin contraseña pero no se pueden modificar.

| Archivo | Páginas | Contenido |
|---|---:|---|
| `panel-tiroideo.pdf` | 1 | Glucemia, anticuerpos antiperoxidasa, T4 libre y TSH |
| `chequeo-completo.pdf` | 5 | Hemograma, química, lípidos, hepatograma, tiroides, serología y orina |

`chequeo-completo.pdf` incluye a propósito filas que el extractor debe **descartar**, según las
decisiones de la sección 9 del contrato: el examen de orina, cuyas filas comparten nombre con
biomarcadores de sangre (por ejemplo "Hemoglobina" o "Glucosa"), y la línea "Interpretación:" de la
serología.

Los resultados que el extractor debe obtener de cada archivo están en
`ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures`, junto con las denominaciones
descartadas. Al agregar un informe nuevo, usar siempre datos inventados y registrar ahí sus resultados
esperados.

**No agregar informes reales**, ni siquiera anonimizados: tachar un dato en un PDF no lo
elimina del texto y git conserva el historial aunque el archivo se borre después.
