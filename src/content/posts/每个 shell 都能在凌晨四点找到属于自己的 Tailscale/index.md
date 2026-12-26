---
title: 每个 shell 都能在凌晨四点找到属于自己的 Tailscale
date: 2026-12-26 03:30:56
tags:
    - 笔记
    - Linux
    - NixOS
    - Tailscale
---

最近在倒腾 NixOS，时隔多年再次回到了这个不可变的函数式系统。

<!-- more -->

在不可变和函数式的基础上，我做了一套可以互相叠加的开发环境管理：各个环境之间几乎是正交的，在互相正交的前提下可以任意组合（除了各种 JDK，这实在是太畜生了）

理解起来很简单，令我们想要得到的的环境为 $E$，JDK21 为 $e_0$，NodeJS 为 $e_1$，则我们想要的环境则为如下：

```math
E = e_0 \circ e_1
```

每个环境都是一个 overlay 函数 $e_i : \mathrm{Pkgs} \to \mathrm{Pkgs}$，叠加便是函数复合。并且互相正交时复合可交换（$e_i \circ e_j = e_j \circ e_i$）。

很遗憾，各种 JDK 恰好是那个不可交换的反例。~但是应该没有人真的需要多个 JDK 复合在一个大文件夹的项目吧。。。~

## 一个很小众变态的需求

因为我在外地工作，而我所居住的地方不方便放我的 NAS，于是它就干脆在我的家里了。

但上面运行了很多属于我自己的服务，于是还是需要我访问回去的。很明显的是，[Tailscale](https://tailscale.com/) 成了我的首选：

- 可以直接把我家里的网络作为出口点，这样接入 `tailnet` 的设备均可以几乎直接视作在了我家网络，我可以正常的访问 Immich、Grafana 和我的各种杂七杂八服务。
- 特殊的网络行为也是正常的
- **_假设，我还希望能与之前我所设计的叠层式开发环境结合呢？_**

## Tailscale 大人怎么说的？

和大模型综合考虑了多种方案，以下是大模型的输出结论整理。

最终我选择了 `独立 netns + 专属 TUN tailscaled` 这个方案。

### 独立 netns + 专属 TUN tailscaled

这个需求其实非常像是[容器网络](https://github.com/podman-container-tools/podman/blob/main/docs/tutorials/basic_networking.md)，因此很自然的想到了 [`netns`](https://www.man7.org/linux/man-pages/man8/ip-netns.8.html)：在本机上实现网络的虚拟化。

> [!NOTE]
> `netns` 全称 `net namespace`，简单介绍一下
>
> A network namespace is logically another copy of the network stack, with its own routes, firewall rules, and network devices.
>
> By default a process inherits its network namespace from its parent. Initially all the processes share the same default network namespace from the init process.
>
> 网络命名空间在逻辑上是网络协议栈的另一份副本，具有其自身的路由、防火墙规则和网络设备。
>
> 默认情况下，进程从其父进程继承其网络命名空间。最初，所有进程共享来自 init 进程的同一默认网络命名空间。

非常直觉符合我的需求。

- 在专属 `netns` 里跑自己的 `tailscaled`（独立 `--socket`/`--statedir`），使用 `ip netns exec` 拉起新的 shell，后代自动继承
- 普通 socket 应用、UDP、ICMP 均可用，并且对程序而言是透明的

#### 公网出口需要 fail-closed

> [!NOTE]
> `fail-closed` 意为“失败时即关闭”。在这里的意思是失败了宁愿直接断网而不是放行。

- Tailscale 默认只管 `tailnet` 互通，公网通过本地链路，如果要公网走出口必须显式 `--exit-node`
- `iptables` 只放行 daemon 的 underlay 出口，其余 `REJECT`

#### DNS 必须要自己处理

- netns 自带 `/etc/netns/NAME/resolv.conf` 和 `nsswitch.conf`
- [Quad100](https://tailscale.com/docs/reference/quad100) 在 Tailscale 正常运行前不可用，需要先用普通 resolver 引导
- `exit node` 默认会接管全域名 DNS，可用 `--accept-dns=false` 关掉

### userspace 代理

意思是使用 `--tun=userspace-networking`

> [!NOTE]
> 让我想起了当年常用的 `proxychains-ng`，真是遥远的记忆

- 只有遵循 SOCKS5/HTTP 代理的应用才走代理
- 静态二进制、清理了 env 的子进程、普通 `ping` 都会直接漏到宿主网络
- 并不能满足 shell 及其所有后代自动可用这个要求

### 使用容器 / VM

这个就不解释了，*很明显不符合我的期待*
