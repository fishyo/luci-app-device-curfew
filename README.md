# luci-app-device-curfew

适用于 OpenWrt 22.03+（`firewall4` / `nftables`）的局域网设备定时断网与家长管控 LuCI 应用。

## 功能

- 按设备 MAC 地址配置星期与断网时段，支持跨午夜（如 `20:20` 至次日 `06:00`）。
- 通过更新 nftables 集合生效，无需重载整个防火墙。
- 规则挂载在 `prerouting` 的 `raw`（`-300`）优先级，先于常见透明代理规则拦截。
- 断网期间放行 DHCPv4 / DHCPv6 / ICMPv6 NDP，维持局域网地址租约。
- 支持临时放行（到期自动恢复），重启或重载防火墙后自动同步状态。

## 安装

安装完成后，在 LuCI 后台进入 **服务 -> 设备网络宵禁** 配置。

### OpenWrt 25.x（`apk`）

```sh
mkdir -p /etc/apk/keys
wget -qO /etc/apk/keys/fishyo-device-curfew.pem https://fishyo.github.io/luci-app-device-curfew/apk/fishyo-device-curfew.pem
echo "https://fishyo.github.io/luci-app-device-curfew/apk/packages.adb" > /etc/apk/repositories.d/device-curfew.list
apk update
apk add luci-app-device-curfew
```

### OpenWrt 22.03 - 24.x（`opkg`）

```sh
wget -qO /tmp/fishyo-device-curfew.pub https://fishyo.github.io/luci-app-device-curfew/opkg/fishyo-device-curfew.pub
opkg-key add /tmp/fishyo-device-curfew.pub
rm -f /tmp/fishyo-device-curfew.pub
echo "src/gz device_curfew https://fishyo.github.io/luci-app-device-curfew/opkg" > /etc/opkg/customfeeds.conf
opkg update
opkg install luci-app-device-curfew
```

备用直链：将上述地址中的 `https://fishyo.github.io/luci-app-device-curfew` 替换为 `https://raw.githubusercontent.com/fishyo/luci-app-device-curfew/gh-pages`。

## 测试

```sh
sh tests/test_device_curfew_ctl.sh
```

## License

[GPL-3.0](LICENSE)
