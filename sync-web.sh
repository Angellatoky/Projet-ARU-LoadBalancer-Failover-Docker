#!/bin/bash

# ============================================================
# Synchronisation bidirectionnelle web1 <-> web2
# Utilise des fichiers "flag" pour éviter la boucle infinie :
# Quand un côté copie vers l'autre, il pose un flag AVANT de copier.
# Le côté qui reçoit la modification vérifie le flag :
#   - flag présent  -> cette modification vient de NOTRE PROPRE copie,
#                       on l'ignore et on supprime le flag
#   - flag absent    -> c'est une vraie modification indépendante,
#                       on synchronise vers l'autre côté
# ============================================================

PROJECT_DIR=~/loadbalancer-projet
FILE1="$PROJECT_DIR/webshared/index.html"
FILE2="$PROJECT_DIR/webshared2/index.html"

FLAG1="/tmp/.sync_flag_web1"   # posé quand on vient d'écrire sur FILE1
FLAG2="/tmp/.sync_flag_web2"   # posé quand on vient d'écrire sur FILE2

echo "🔄 Surveillance des modifications démarrée..."
echo "   web1 : $FILE1"
echo "   web2 : $FILE2"

# --- Sens 1 : web1 a changé -> on synchronise vers web2 ---
sync_1_vers_2() {
    while inotifywait -e modify "$FILE1" > /dev/null 2>&1; do
        if [ -f "$FLAG1" ]; then
            # Cette modification vient de notre propre copie (web2 -> web1)
            # On l'ignore pour ne pas relancer une synchro dans l'autre sens
            rm -f "$FLAG1"
            continue
        fi

        echo "⚡ Modification détectée sur web1. Synchronisation vers web2..."

        # On prévient le futur "watcher" de web2 : la modification qui arrive
        # sur FILE2 va venir de nous, pas d'un vrai changement indépendant
        touch "$FLAG2"

        cp "$FILE1" "$FILE2"
        echo "web1" > "$PROJECT_DIR/webshared/server-id"
        echo "web2" > "$PROJECT_DIR/webshared2/server-id"

        echo "✅ Synchronisation terminée (web1 → web2)"
    done
}

# --- Sens 2 : web2 a changé -> on synchronise vers web1 ---
sync_2_vers_1() {
    while inotifywait -e modify "$FILE2" > /dev/null 2>&1; do
        if [ -f "$FLAG2" ]; then
            rm -f "$FLAG2"
            continue
        fi

        echo "⚡ Modification détectée sur web2. Synchronisation vers web1..."

        touch "$FLAG1"

        cp "$FILE2" "$FILE1"
        echo "web1" > "$PROJECT_DIR/webshared/server-id"
        echo "web2" > "$PROJECT_DIR/webshared2/server-id"

        echo "✅ Synchronisation terminée (web2 → web1)"
    done
}

# Les deux surveillances doivent tourner EN MÊME TEMPS (pas l'une après l'autre)
sync_1_vers_2 &
PID1=$!
sync_2_vers_1 &
PID2=$!

# Nettoyage propre si on arrête le script avec Ctrl+C
trap "echo '🛑 Arrêt de la surveillance...'; kill $PID1 $PID2 2>/dev/null; rm -f $FLAG1 $FLAG2; exit 0" SIGINT SIGTERM

# On attend que les deux processus en arrière-plan tournent indéfiniment
wait