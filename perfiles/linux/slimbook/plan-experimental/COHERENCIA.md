# Microcarga de coherencia: token y falso compartimiento

Complemento autocontenido, no reemplaza ramas/punteros de la [PR #12](https://github.com/CarlosUrda/Archivos-Configuracion/pull/12).
Un proceso con dos hilos propios y afinidad temporal, dos segundos de tope verificado por lecturas acotadas del reloj y un millón de rondas como límite absoluto. No ejecutar el máximo para probar el binario ni usarlo durante el corte. No instala nada ni toca archivos o estados operativos.

```sh
cc -std=c17 -O2 -Wall -Wextra -Werror -pthread -o coherencia coherencia.c
python3 -I -B prueba-coherencia.py
objdump -d coherencia
```

- **token:** dos hilos alternan lectura acquire y escritura release de un único token. El resultado representa espera, sincronización y coherencia de ese bucle, no «latencia pura de la caché». El contador final debe ser 2×rondas.
- **shared/padded:** cada hilo incrementa un contador distinto con la misma operación atómica relajada. La variante shared pone los contadores en la misma línea; padded los separa en dos líneas de 64 B. Confirmar que la línea real es de 64 B antes de atribuir falso compartimiento. No tratar RMW atómico como ancho de banda de memoria.
- Afinidad y arranque de los hilos son antes de liberar la barrera. Se registran duración de cada trabajador y ventana común (que también incluye fin de ejecución y join), sin confundirlas. Las cuatro pruebas de contrato ejecutan solo ocho rondas, no son benchmarks. Se verificaron en desensamblado los RMW con prefijo de bloqueo y el pause de cortesía en la espera.
- Comparar mismo binario y pares efectivos según topología: SMT, núcleos del mismo L3 y L3 separados. Empezar por trabajo fijo pequeño y 5 pares AB/BA, registrar GHz efectivo si se puede verificar sin permisos adicionales, reloj, carga ajena y temperatura. Mismo algoritmo y colocación, variar solo presencia de relleno; el test token tiene una pregunta distinta.
- Para relacionarlo con tareas reales, considerar si un perfil típico usa paso de mensajes o contadores contiguos y frecuente escritura concurrente antes de extrapolar. Git/SQLite pueden responder a disco y latencia de sync; no deducir mejoras de I/O ni modificar afinidad permanente de esos procesos por este ensayo. Si no se acredita un cuello, conservar la configuración.
