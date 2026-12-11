#ifndef SHOVEY_CLASSIC_API_H
#define SHOVEY_CLASSIC_API_H

#include <stdint.h>

int ClassicApiStateSize(void);
int ClassicApiLoad(const uint8_t *hex, int level);
int ClassicApiEncode(uint8_t *out);
void ClassicApiDecode(const uint8_t *data);
void ClassicApiReset(void);
int ClassicApiAct(int action);
int ClassicApiWon(void);
int ClassicApiLost(void);
int ClassicApiRemaining(void);
int ClassicApiProgress(void);
int ClassicApiPlayerByte(void);
int ClassicApiFacingByte(void);
int ClassicApiFacings(void);
int ClassicApiWalker(void);
void ClassicApiSetWalker(int walker);
int ClassicApiPlainStep(int direction);
int ClassicApiActions(void);
int ClassicApiWastedThrow(void);
int ClassicApiWalkerFree(int action);
int ClassicApiDead(void);
void ClassicApiFocus(void);
int ClassicApiActionCost(int action);
int ClassicApiEstimate(void);
int ClassicApiPushKind(int action);
int ClassicApiActionFeatures(int action);
int ClassicApiPlayer(void);
int ClassicApiGround(int at);
int ClassicApiNeighbor(int at, int direction);

int shovey_solver_main(int argc, char **argv);

#endif
