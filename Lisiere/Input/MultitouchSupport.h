// Déclarations minimales pour MultitouchSupport.framework (API PRIVÉE d'Apple).
// Seule la disposition mémoire est déclarée ici : les fonctions sont résolues avec
// dlsym dans MultitouchBridge.swift, pour que l'app démarre même si Apple les retire.
#ifndef LISIERE_MULTITOUCH_SUPPORT_H
#define LISIERE_MULTITOUCH_SUPPORT_H

#include <stdint.h>

typedef struct { float x; float y; } MTVector;
typedef struct { MTVector position; MTVector velocity; } MTReadout;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;   // stable tant que le doigt reste posé
    int32_t state;        // 3 = contact, 4 = posé ; le reste = survol ou départ
    int32_t fingerID;
    int32_t handID;
    MTReadout normalized; // 0...1, origine en bas à gauche
    float size;
    int32_t reserved1;
    float angle;
    float majorAxis;
    float minorAxis;
    MTReadout absolute;   // millimètres
    int32_t reserved2;
    int32_t reserved3;
    float density;
} MTTouch;

_Static_assert(sizeof(MTTouch) == 96, "Disposition MTTouch inattendue");

#endif
