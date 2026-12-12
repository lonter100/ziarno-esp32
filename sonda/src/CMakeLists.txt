idf_component_register(SRCS "main.c" "slad.S" INCLUDE_DIRS "."
                       REQUIRES esp_wifi esp_event nvs_flash esp_netif esp_rom esp_phy)
