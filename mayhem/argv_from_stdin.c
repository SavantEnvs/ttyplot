// mayhem/argv_from_stdin.c — fuzz ttyplot's command-line options together with its data.
//
// ttyplot.c is compiled with -Dmain=ttyplot_main. This main reads the FIRST line of
// stdin (one byte at a time with read(), so nothing past the newline is consumed),
// splits it on spaces/tabs into at most MAX_ARGS options, and calls ttyplot's own
// main with them. The rest of stdin is the number stream ttyplot plots, read by
// ttyplot itself. One call per process, so getopt state is fresh for every input.
#include <string.h>
#include <unistd.h>

#define MAX_ARGS 16
#define MAX_LINE 512

int ttyplot_main(int argc, char *argv[]);

int main(void) {
    static char line[MAX_LINE + 1];
    size_t len = 0;
    char c;
    while (len < MAX_LINE && read(STDIN_FILENO, &c, 1) == 1 && c != '\n')
        line[len++] = c;
    line[len] = '\0';

    char *argv[MAX_ARGS + 2];
    int argc = 0;
    argv[argc++] = "ttyplot";
    for (char *tok = strtok(line, " \t"); tok && argc <= MAX_ARGS; tok = strtok(NULL, " \t"))
        argv[argc++] = tok;
    argv[argc] = NULL;
    return ttyplot_main(argc, argv);
}
