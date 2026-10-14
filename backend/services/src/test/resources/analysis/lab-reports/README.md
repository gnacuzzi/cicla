# Informes de laboratorio sintéticos

PDFs de prueba para la carga y la extracción de análisis de sangre. **Todos los datos son
inventados**: paciente, profesional, laboratorio, documento, protocolo, fechas y valores. Ningún
archivo de esta carpeta proviene de una persona real.

Cada informe copia el **diseño** de un laboratorio distinto, porque no existe un formato común entre
laboratorios. El extractor no debe depender de un diseño en particular: estos archivos sirven para
comprobar que funcione con varios.

| Archivo | Págs. | Diseño que imita |
|---|---:|---|
| `panel-tiroideo.pdf` | 1 | Laboratorio 1: determinaciones destacadas con el valor y el rango por encima del nombre |
| `chequeo-completo.pdf` | 5 | Laboratorio 1: hemograma en tabla, química, lípidos, hepatograma, tiroides, serología y orina |
| `informe-mayusculas-con-marcas.pdf` | 2 | Laboratorio 2: tipografía monoespaciada, nombres en mayúsculas con sangría y marcas ↑ ↓ |
| `informe-con-resultado-anterior.pdf` | 2 | Laboratorio 3: columna de resultados anteriores y separador de miles |
| `informe-formula-relativa-y-absoluta.pdf` | 2 | Laboratorio 4: fórmula relativa y absoluta en la misma fila |

Casos que reúnen entre todos:

- valores con coma decimal (`4,62`), punto decimal o separador de miles (`4.510.000`), comparadores
  (`< 15,0`) y valores textuales (`No reactivo`, `Normal`, `Se observan elementos normales.`);
- valor y unidad en la misma línea, a veces separados por marcas ↑ ↓ que no forman parte del valor;
- el valor y el rango por encima o por debajo de la línea base del nombre, o en una línea propia;
- rangos de varias líneas, a veces cortados (`100 -` / `129`), o debajo del resultado;
- nombres partidos en dos líneas, con sangría o con ":" final;
- etiquetas genéricas ("Resultado:", "VALOR HALLADO") cuyo nombre está en el título anterior;
- dos valores en la misma fila (fórmula relativa y absoluta);
- una columna de resultados anteriores, con valores y fechas que no se extraen;
- filas que no son resultados (fecha de última menstruación, títulos, métodos) y un código de barras
  impreso como texto;
- cabecera y pie repetidos en cada página, con fechas que no son la del análisis;
- con y sin encriptación por contraseña de propietario.

Los resultados que el extractor debe obtener de cada archivo están en
`ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures`, junto con las denominaciones que
debe **descartar**, según las decisiones de la sección 9.1 del contrato: el examen de orina (sus
filas comparten nombre con biomarcadores de sangre), la línea "Interpretación:" de la serología, las
etiquetas genéricas y las filas que no son resultados.

Al agregar un informe, usar siempre datos inventados y registrar sus resultados esperados en esa
clase. **No agregar informes reales**, ni siquiera anonimizados: tachar un dato en un PDF no lo
elimina del texto y git conserva el historial aunque el archivo se borre después.
