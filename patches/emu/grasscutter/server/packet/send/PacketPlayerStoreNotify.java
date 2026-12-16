package emu.grasscutter.server.packet.send;

import emu.grasscutter.Grasscutter;
import emu.grasscutter.config.Configuration;
import emu.grasscutter.game.inventory.GameItem;
import emu.grasscutter.game.inventory.ItemType;
import emu.grasscutter.game.player.Player;
import emu.grasscutter.game.systems.ArtifactTransmuterSystem;
import emu.grasscutter.net.packet.BasePacket;
import emu.grasscutter.net.packet.PacketOpcodes;
import emu.grasscutter.net.proto.ItemOuterClass.Item;
import emu.grasscutter.net.proto.PlayerStoreNotifyOuterClass.PlayerStoreNotify;
import emu.grasscutter.net.proto.StoreTypeOuterClass.StoreType;
import java.util.ArrayList;
import java.util.List;

/**
 * KCP-safe PacketPlayerStoreNotify override.
 *
 * kcp-highway enforces a hard limit of 255 fragments per message
 * (255 * 1372 = 349,860 bytes). Large inventories exceed this ceiling in a
 * single PlayerStoreNotify and are silently dropped on login (Kcp.send == -2).
 *
 * This override prioritizes equipped items and non-reliquary items inside an
 * initial packet capped at 200 KB, and streams remaining items in <= 160 KB
 * StoreItemChangeNotify batches staggered across scheduler ticks.
 */
public class PacketPlayerStoreNotify extends BasePacket {
    private static final int MAX_INITIAL_BYTES = 200_000;
    private static final int MAX_CHUNK_BYTES = 160_000;

    public PacketPlayerStoreNotify(Player player) {
        super(PacketOpcodes.PlayerStoreNotify);
        this.buildHeader(2);

        PlayerStoreNotify.Builder store = PlayerStoreNotify.newBuilder()
            .setStoreType(StoreType.StoreType_STORE_PACK)
            .setWeightLimit(Configuration.GAME_OPTIONS.inventoryLimits.all);

        List<GameItem> priority = new ArrayList<>();
        List<GameItem> unequippedRelics = new ArrayList<>();
        for (GameItem item : player.getInventory()) {
            if (item.getItemType() == ItemType.ITEM_RELIQUARY && !item.isEquipped()) {
                unequippedRelics.add(item);
            } else {
                priority.add(item);
            }
        }

        List<GameItem> overflow = new ArrayList<>();
        int initialBytes = 64;
        int initialCount = 0;

        for (GameItem item : priority) {
            Item proto = item.toProto();
            int sz = proto.getSerializedSize() + 4;
            if (initialBytes + sz <= MAX_INITIAL_BYTES || item.isEquipped()) {
                store.addItemList(proto);
                initialBytes += sz;
                initialCount++;
            } else {
                overflow.add(item);
            }
        }

        for (GameItem item : unequippedRelics) {
            Item proto = item.toProto();
            int sz = proto.getSerializedSize() + 4;
            if (initialBytes + sz <= MAX_INITIAL_BYTES) {
                store.addItemList(proto);
                initialBytes += sz;
                initialCount++;
            } else {
                overflow.add(item);
            }
        }

        this.setData(store.build());

        if (!overflow.isEmpty()) {
            List<List<GameItem>> batches = new ArrayList<>();
            List<GameItem> cur = new ArrayList<>();
            int curBytes = 64;
            for (GameItem item : overflow) {
                int sz = item.toProto().getSerializedSize() + 4;
                if (!cur.isEmpty() && curBytes + sz > MAX_CHUNK_BYTES) {
                    batches.add(cur);
                    cur = new ArrayList<>();
                    curBytes = 64;
                }
                cur.add(item);
                curBytes += sz;
            }
            if (!cur.isEmpty()) {
                batches.add(cur);
            }

            Grasscutter.getLogger().info(
                "PlayerStoreNotify chunked uid={} initial={} (~{}B) overflow={} in {} batches",
                player.getUid(), initialCount, initialBytes, overflow.size(), batches.size()
            );

            for (int i = 0; i < batches.size(); i++) {
                final List<GameItem> batch = batches.get(i);
                final int delayTicks = i + 1;
                Grasscutter.getGameServer().getScheduler().scheduleDelayedTask(() -> {
                    var session = player.getSession();
                    if (session != null && session.isConnected()) {
                        session.send(new PacketStoreItemChangeNotify(batch));
                    }
                }, delayTicks);
            }
        }

        ArtifactTransmuterSystem.clearLoginOfferFlag(player.getUid());
        Grasscutter.getGameServer().getScheduler().scheduleDelayedTask(() -> {
            if (player.getSession() != null && player.getSession().isConnected()) {
                ArtifactTransmuterSystem.sendLoginNotifyOnce(player);
            } else {
                Grasscutter.getLogger().debug(
                    "ArtifactTransmuter login Offer skipped uid={} (no session)",
                    player.getUid()
                );
            }
        }, 8);
    }
}
