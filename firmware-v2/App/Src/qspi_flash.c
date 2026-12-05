/*
 * qspi_flash.c - Driver QSPI MX25R6435F (mode indirect, commandes sur 1 ligne)
 *
 * On utilise volontairement les commandes 1 ligne (READ 0x03, PP 0x02) :
 * c'est le mode le plus simple et le plus robuste. Le débit reste
 * largement suffisant pour des enregistrements GPS de 16 octets.
 */
#include "qspi_flash.h"
#include "main.h"
#include "app_log.h"
#include <string.h>

extern QSPI_HandleTypeDef hqspi;

/* Commandes MX25R6435F */
#define CMD_RSTEN  0x66
#define CMD_RST    0x99
#define CMD_RDID   0x9F
#define CMD_RDSR   0x05
#define CMD_WREN   0x06
#define CMD_READ   0x03
#define CMD_PP     0x02
#define CMD_SE     0x20
#define CMD_DP     0xB9
#define CMD_RDP    0xAB

#define SR_WIP     0x01   /* écriture/effacement en cours */
#define SR_WEL     0x02   /* write enable latch          */

#define QF_HAL_TIMEOUT   100u   /* ms, pour une commande          */
#define QF_PP_TIMEOUT     20u   /* ms, page program (max ~10 ms)  */
#define QF_SE_TIMEOUT    500u   /* ms, effacement secteur (max ~240 ms) */

static uint8_t s_ready = 0;

static void base_cmd(QSPI_CommandTypeDef *c, uint8_t ins)
{
    memset(c, 0, sizeof(*c));
    c->InstructionMode   = QSPI_INSTRUCTION_1_LINE;
    c->Instruction       = ins;
    c->AddressMode       = QSPI_ADDRESS_NONE;
    c->AddressSize       = QSPI_ADDRESS_24_BITS;
    c->AlternateByteMode = QSPI_ALTERNATE_BYTES_NONE;
    c->DataMode          = QSPI_DATA_NONE;
    c->DummyCycles       = 0;
    c->DdrMode           = QSPI_DDR_MODE_DISABLE;
    c->DdrHoldHalfCycle  = QSPI_DDR_HHC_ANALOG_DELAY;
    c->SIOOMode          = QSPI_SIOO_INST_EVERY_CMD;
}

static int cmd_only(uint8_t ins)
{
    QSPI_CommandTypeDef c;
    base_cmd(&c, ins);
    return (HAL_QSPI_Command(&hqspi, &c, QF_HAL_TIMEOUT) == HAL_OK) ? QF_OK : QF_ERR_HAL;
}

static int cmd_read(uint8_t ins, uint8_t *buf, uint32_t n)
{
    QSPI_CommandTypeDef c;
    base_cmd(&c, ins);
    c.DataMode = QSPI_DATA_1_LINE;
    c.NbData   = n;
    if (HAL_QSPI_Command(&hqspi, &c, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    if (HAL_QSPI_Receive(&hqspi, buf, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    return QF_OK;
}

static int read_sr(uint8_t *sr) { return cmd_read(CMD_RDSR, sr, 1); }

static int wait_ready(uint32_t timeout_ms)
{
    uint32_t t0 = HAL_GetTick();
    uint8_t sr;
    do {
        if (read_sr(&sr) != QF_OK) return QF_ERR_HAL;
        if ((sr & SR_WIP) == 0) return QF_OK;
    } while ((HAL_GetTick() - t0) < timeout_ms);
    return QF_ERR_BUSY;
}

static int write_enable(void)
{
    uint8_t sr;
    if (cmd_only(CMD_WREN) != QF_OK) return QF_ERR_HAL;
    if (read_sr(&sr) != QF_OK)       return QF_ERR_HAL;
    return (sr & SR_WEL) ? QF_OK : QF_ERR_WEL;
}

int QF_ReadId(uint8_t id[3]) { return cmd_read(CMD_RDID, id, 3); }

int QF_Init(void)
{
    uint8_t id[3] = {0};
    s_ready = 0;

    (void)QF_WakeUp();                 /* au cas où elle dormait (deep power-down) */
    if (cmd_only(CMD_RSTEN) != QF_OK) return QF_ERR_HAL;
    if (cmd_only(CMD_RST)   != QF_OK) return QF_ERR_HAL;
    HAL_Delay(1);                      /* tRST max ~ 12 ms si effacement en cours, 1 ms sinon */
    if (wait_ready(QF_SE_TIMEOUT) != QF_OK) return QF_ERR_BUSY;

    if (QF_ReadId(id) != QF_OK) return QF_ERR_HAL;
    App_Log("[QSPI] id = %02X %02X %02X\r\n", id[0], id[1], id[2]);
    if (id[0] != 0xC2 || id[1] != 0x28 || id[2] != 0x17) return QF_ERR_ID;

    s_ready = 1;
    return QF_OK;
}

int QF_IsReady(void) { return s_ready; }

int QF_Read(uint32_t addr, uint8_t *buf, uint32_t len)
{
    QSPI_CommandTypeDef c;
    if (!buf || len == 0 || addr + len > QF_SIZE) return QF_ERR_ARG;
    base_cmd(&c, CMD_READ);
    c.AddressMode = QSPI_ADDRESS_1_LINE;
    c.Address     = addr;
    c.DataMode    = QSPI_DATA_1_LINE;
    c.NbData      = len;
    if (HAL_QSPI_Command(&hqspi, &c, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    if (HAL_QSPI_Receive(&hqspi, buf, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    return QF_OK;
}

static int page_program(uint32_t addr, const uint8_t *buf, uint32_t len)
{
    QSPI_CommandTypeDef c;
    int r = write_enable();
    if (r != QF_OK) return r;
    base_cmd(&c, CMD_PP);
    c.AddressMode = QSPI_ADDRESS_1_LINE;
    c.Address     = addr;
    c.DataMode    = QSPI_DATA_1_LINE;
    c.NbData      = len;
    if (HAL_QSPI_Command(&hqspi, &c, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    if (HAL_QSPI_Transmit(&hqspi, (uint8_t *)buf, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    return wait_ready(QF_PP_TIMEOUT);
}

int QF_Write(uint32_t addr, const uint8_t *buf, uint32_t len)
{
    if (!buf || len == 0 || addr + len > QF_SIZE) return QF_ERR_ARG;
    while (len) {
        /* ne jamais dépasser la fin de la page de 256 octets */
        uint32_t room  = QF_PAGE_SIZE - (addr % QF_PAGE_SIZE);
        uint32_t chunk = (len < room) ? len : room;
        int r = page_program(addr, buf, chunk);
        if (r != QF_OK) return r;
        addr += chunk; buf += chunk; len -= chunk;
    }
    return QF_OK;
}

int QF_EraseSector(uint32_t addr)
{
    QSPI_CommandTypeDef c;
    int r;
    if ((addr % QF_SECTOR_SIZE) != 0 || addr >= QF_SIZE) return QF_ERR_ARG;
    r = write_enable();
    if (r != QF_OK) return r;
    base_cmd(&c, CMD_SE);
    c.AddressMode = QSPI_ADDRESS_1_LINE;
    c.Address     = addr;
    if (HAL_QSPI_Command(&hqspi, &c, QF_HAL_TIMEOUT) != HAL_OK) return QF_ERR_HAL;
    return wait_ready(QF_SE_TIMEOUT);
}

int QF_IsErased(uint32_t addr, uint32_t len)
{
    uint8_t tmp[64];
    while (len) {
        uint32_t n = (len < sizeof(tmp)) ? len : sizeof(tmp);
        if (QF_Read(addr, tmp, n) != QF_OK) return 0;
        for (uint32_t i = 0; i < n; i++) if (tmp[i] != 0xFF) return 0;
        addr += n; len -= n;
    }
    return 1;
}

int QF_DeepPowerDown(void)
{
    int r = cmd_only(CMD_DP);
    return r;
}

int QF_WakeUp(void)
{
    int r = cmd_only(CMD_RDP);
    /* tRES1 : ~35 µs avant que la flash réponde ; 1 ms suffit largement */
    HAL_Delay(1);
    return r;
}

int QF_SelfTest(void)
{
    const uint32_t addr = QF_SIZE - QF_SECTOR_SIZE;   /* dernier secteur : 0x7FF000 */
    uint8_t wr[300], rd[300];
    int r;

    for (uint32_t i = 0; i < sizeof(wr); i++) wr[i] = (uint8_t)(i * 7u + 3u);

    r = QF_EraseSector(addr);
    if (r != QF_OK) { App_Log("[QSPI] erase err %d\r\n", r); return r; }
    if (!QF_IsErased(addr, QF_SECTOR_SIZE)) { App_Log("[QSPI] not blank after erase\r\n"); return QF_ERR_HAL; }

    /* 300 octets à l'adresse +200 : l'écriture traverse une frontière de page */
    r = QF_Write(addr + 200u, wr, sizeof(wr));
    if (r != QF_OK) { App_Log("[QSPI] write err %d\r\n", r); return r; }

    memset(rd, 0, sizeof(rd));
    r = QF_Read(addr + 200u, rd, sizeof(rd));
    if (r != QF_OK) { App_Log("[QSPI] read err %d\r\n", r); return r; }
    if (memcmp(wr, rd, sizeof(wr)) != 0) { App_Log("[QSPI] compare FAIL\r\n"); return QF_ERR_HAL; }

    (void)QF_EraseSector(addr);   /* on laisse le secteur propre */
    App_Log("[QSPI] self-test OK (erase/write/read 300 B)\r\n");
    return QF_OK;
}
