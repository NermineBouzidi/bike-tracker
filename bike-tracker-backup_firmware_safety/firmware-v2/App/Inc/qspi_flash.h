/*
 * qspi_flash.h - Driver QSPI pour la flash MX25R6435F (8 Mo) de la carte B-L475E-IOT01A
 *
 * Organisation : 8 Mo = 2048 secteurs de 4 Ko ; page d'écriture = 256 octets.
 * Une écriture ne peut que passer des bits de 1 à 0 : il faut effacer
 * le secteur (tout à 0xFF) avant de réécrire dessus.
 */
#ifndef QSPI_FLASH_H
#define QSPI_FLASH_H

#include <stdint.h>

#define QF_SIZE         (8u * 1024u * 1024u)  /* 8 Mo                */
#define QF_SECTOR_SIZE  4096u                 /* plus petit effacement */
#define QF_PAGE_SIZE    256u                  /* plus grande écriture d'un coup */
#define QF_SECTOR_COUNT (QF_SIZE / QF_SECTOR_SIZE)

/* Codes de retour : 0 = OK, négatif = erreur */
#define QF_OK        0
#define QF_ERR_HAL  -1
#define QF_ERR_ID   -2
#define QF_ERR_BUSY -3
#define QF_ERR_ARG  -4
#define QF_ERR_WEL  -5

int  QF_Init(void);                 /* reset + lecture de l'ID (attendu C2 28 17) */
int  QF_IsReady(void);
int  QF_ReadId(uint8_t id[3]);
int  QF_Read(uint32_t addr, uint8_t *buf, uint32_t len);
int  QF_Write(uint32_t addr, const uint8_t *buf, uint32_t len); /* découpe par pages */
int  QF_EraseSector(uint32_t addr);  /* adresse alignée sur 4 Ko */
int  QF_IsErased(uint32_t addr, uint32_t len); /* 1 si tout vaut 0xFF */
int  QF_DeepPowerDown(void);         /* avant Stop 2 */
int  QF_WakeUp(void);                /* après le réveil */
int  QF_SelfTest(void);              /* test destructif sur le DERNIER secteur */

#endif
