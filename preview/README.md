# Vista previa local

La pantalla de inicio real en el navegador, para probar los cambios antes de instalarlos en la tele.

- Son reales: el diseño, el manejo con las flechas, el clima y las luces (a través del hub de la PC).
- Son de ejemplo: las apps y lo que se estaba viendo. No abre apps ni cambia fondos.

Descargar el artefacto `mi-launcher-vista-previa` y abrir `Abrir vista previa.cmd` (necesita Python 3).
Flechas para moverse, Enter para OK y Escape para volver.

Para compilarla: `flutter build web --release -t lib/main_preview.dart --no-web-resources-cdn`.
