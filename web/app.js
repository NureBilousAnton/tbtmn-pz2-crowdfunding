import { ethers } from "https://cdn.jsdelivr.net/npm/ethers@6.17.0/dist/ethers.min.js";

const SEPOLIA_HEX = "0xaa36a7";
const PAGE_SIZE = 5;
const EVENT_LIMIT = 8;
const LOG_CHUNK = 1000;
const STATES = ["активна", "успішна", "провалена", "виплачено"];
const STATE_REASONS = ["ще триває", "успішна", "провалена", "вже виплачена"];

const ERRORS = {
  NotCreator: () => "цей акаунт не схвалено як автора кампаній",
  EmptyTitle: () => "вкажіть назву кампанії",
  ZeroGoal: () => "ціль має бути більшою за нуль",
  InvalidDuration: () => "тривалість має бути від 1 хвилини до 90 днів",
  CampaignNotFound: (id) => `кампанію #${id} не знайдено`,
  ZeroAmount: () => "сума внеску має бути більшою за нуль",
  WrongState: (id, state) => `дія недоступна, бо кампанія #${id} ${STATE_REASONS[Number(state)]}`,
  NotCampaignCreator: (id) => `кошти кампанії #${id} може забрати лише її автор`,
  NothingToRefund: (id) => `у кампанії #${id} немає вашого внеску для повернення`,
  NothingToClaim: (id) => `у кампанії #${id} немає вашого внеску, за який належить винагорода`,
  TransferFailed: () => "отримувач не прийняв переказ ETH",
  EnforcedPause: () => "платформу призупинено адміністратором",
  ExpectedPause: () => "платформа і так працює",
  AccessControlUnauthorizedAccount: () => "у цього акаунта немає потрібної ролі",
  ZeroAddress: () => "вкажіть адресу",
  EmptyName: () => "вкажіть ім'я автора",
  NotApproved: (account) => `${short(account)} не є активним автором`,
  SafeCastOverflowedUintDowncast: () => "сума завелика",
};

const $ = (id) => document.getElementById(id);
const short = (address) => `${address.slice(0, 6)}...${address.slice(-4)}`;
const eth = (wei) => Number(ethers.formatEther(wei)).toLocaleString("uk-UA", { maximumFractionDigits: 4 });

let provider;
let account;
let deployment;
let contracts;
let page = 0;
let lastBlock;
const events = [];
const typedAmounts = new Map();

async function abi(name) {
  return (await fetch(`abi/${name}.json`)).json();
}

function showStatus(kind, text) {
  const status = $("status");
  status.hidden = false;
  status.className = kind;
  status.textContent = text;
}

function explain(error) {
  if (error.code === "ACTION_REJECTED") return "транзакцію відхилено в гаманці";
  if (error.code === "INSUFFICIENT_FUNDS") return "недостатньо ETH на рахунку";
  if (error.code === "INVALID_ARGUMENT") return "перевірте значення в полях форми";

  let parsed = error.revert;
  const data = error.data ?? error.info?.error?.data;
  if (!parsed && data) {
    for (const contract of Object.values(contracts ?? {})) {
      parsed = contract.interface.parseError(data);
      if (parsed) break;
    }
  }
  if (parsed) {
    const explainer = ERRORS[parsed.name];
    return explainer ? explainer(...parsed.args) : parsed.name;
  }

  return error.shortMessage ?? error.message;
}

async function send(label, action, onConfirmed) {
  try {
    showStatus("pending", `${label}: підтвердіть транзакцію в гаманці...`);
    const tx = await action();

    showStatus("pending", `${label}: очікує підтвердження, транзакція ${short(tx.hash)}`);
    const receipt = await tx.wait();

    showStatus("ok", `${label}: підтверджено в блоці ${receipt.blockNumber}`);
    onConfirmed?.();
  } catch (error) {
    showStatus("error", `${label}: ${explain(error)}`);
  } finally {
    await refresh();
  }
}

async function connect() {
  if (!window.ethereum) {
    showStatus("error", "Гаманець не знайдено, встановіть MetaMask");
    return;
  }

  provider = new ethers.BrowserProvider(window.ethereum);
  provider.pollingInterval = 1000;
  try {
    [account] = await provider.send("eth_requestAccounts", []);
  } catch (error) {
    showStatus("error", `Підключення: ${explain(error)}`);
    return;
  }
  window.ethereum.on?.("accountsChanged", () => location.reload());
  window.ethereum.on?.("chainChanged", () => location.reload());

  const network = await provider.getNetwork();
  deployment = await fetch(`deployments/${network.chainId}.json`)
    .then((response) => (response.ok ? response.json() : null))
    .catch(() => null);

  $("connect").hidden = true;
  if (!deployment) {
    $("wrong-network-text").textContent =
      `Мережа ${network.name} (chain id ${network.chainId}) не підтримується. Контракти розгорнуто в Sepolia.`;
    $("wrong-network").hidden = false;
    return;
  }

  const signer = await provider.getSigner();
  contracts = {
    crowdfunding: new ethers.Contract(deployment.crowdfunding, await abi("Crowdfunding"), signer),
    registry: new ethers.Contract(deployment.registry, await abi("CreatorRegistry"), signer),
    token: new ethers.Contract(deployment.token, await abi("RewardToken"), signer),
  };

  $("network").textContent = network.chainId === 11155111n ? "Sepolia" : `локальна (chain id ${network.chainId})`;
  $("address").textContent = account;
  for (const id of ["account", "campaigns", "events"]) $(id).hidden = false;

  lastBlock = await provider.getBlockNumber();
  await refresh();
  provider.on("block", onBlock);

  try {
    await loadHistory(lastBlock);
  } catch (error) {
    showStatus("error", `Історія подій: ${explain(error)}`);
  }
}

async function switchNetwork() {
  try {
    await window.ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: SEPOLIA_HEX }] });
  } catch (error) {
    showStatus("error", `Перемикання мережі: ${explain(error)}`);
  }
}

function describe({ name, args: a }) {
  switch (name) {
    case "CampaignCreated":
      return `кампанію #${a.id} "${a.title}" створено, ціль ${eth(a.goal)} ETH`;
    case "Contributed":
      return `${short(a.contributor)} вніс ${eth(a.amount)} ETH у #${a.id}, зібрано ${eth(a.raised)} ETH`;
    case "Refunded":
      return `${short(a.contributor)} повернув ${eth(a.amount)} ETH з #${a.id}`;
    case "Withdrawn":
      return `автор ${short(a.creator)} забрав ${eth(a.amount)} ETH з #${a.id}`;
    case "RewardClaimed":
      return `${short(a.contributor)} отримав ${eth(a.amount)} CRWD за #${a.id}`;
    case "CreatorApproved":
      return `схвалено автора ${short(a.creator)} (${a.name})`;
    case "CreatorRevoked":
      return `відкликано автора ${short(a.creator)}`;
    case "Paused":
      return "платформу призупинено";
    case "Unpaused":
      return "роботу платформи відновлено";
    default:
      return null;
  }
}

// Public RPC nodes limit the block range of eth_getLogs, so long spans are read in chunks
async function collect(from, to) {
  const addresses = [deployment.registry, deployment.crowdfunding];
  const found = [];
  for (let start = from; start <= to; start += LOG_CHUNK) {
    const end = Math.min(start + LOG_CHUNK - 1, to);
    for (const log of await provider.getLogs({ address: addresses, fromBlock: start, toBlock: end })) {
      const contract = log.address.toLowerCase() === deployment.registry.toLowerCase() ? contracts.registry : contracts.crowdfunding;
      const parsed = contract.interface.parseLog(log);
      const text = parsed && describe(parsed);
      if (text) found.push({ block: log.blockNumber, index: log.index, text });
    }
  }
  found.sort((a, b) => a.block - b.block || a.index - b.index);
  return found;
}

async function loadHistory(to) {
  const history = await collect(deployment.startBlock, to);
  events.unshift(...history);
  renderEvents();
}

async function onBlock(blockNumber) {
  if (blockNumber <= lastBlock) return;
  const from = lastBlock + 1;
  lastBlock = blockNumber;

  // Every block can end a campaign, so the state is re-read even without new events
  const fresh = await collect(from, blockNumber);
  if (fresh.length > 0) {
    events.push(...fresh);
    renderEvents();
  }
  await refresh();
}

function renderEvents() {
  $("event-list").replaceChildren(
    ...events
      .slice(-EVENT_LIMIT)
      .reverse()
      .map((event) => {
        const item = document.createElement("li");
        item.textContent = `блок ${event.block}: ${event.text}`;
        return item;
      }),
  );
}

async function refresh() {
  if (!contracts) return;
  const { crowdfunding, registry, token } = contracts;

  const [moderator, pauser, creator, paused, balance, rewards, count, latest] = await Promise.all([
    registry.hasRole(await registry.MODERATOR_ROLE(), account),
    crowdfunding.hasRole(await crowdfunding.PAUSER_ROLE(), account),
    registry.isCreator(account),
    crowdfunding.paused(),
    provider.getBalance(account),
    token.balanceOf(account),
    crowdfunding.campaignCount(),
    provider.getBlock("latest"),
  ]);

  const roles = [moderator && "модератор", pauser && "адміністратор", creator && "автор"].filter(Boolean);
  $("roles").textContent = roles.length ? roles.join(", ") : "вкладник";
  $("eth").textContent = eth(balance);
  $("crwd").textContent = eth(rewards);
  $("paused").hidden = !paused;
  $("moderation").hidden = !moderator;
  $("admin").hidden = !pauser;
  $("create").hidden = !creator;

  const total = Number(count);
  page = Math.min(page, Math.max(0, Math.ceil(total / PAGE_SIZE) - 1));
  const offset = page * PAGE_SIZE;
  const campaigns = await crowdfunding.getCampaigns(offset, PAGE_SIZE);
  const details = await Promise.all(
    campaigns.map((_, i) =>
      Promise.all([crowdfunding.state(offset + i), crowdfunding.contributionOf(offset + i, account)]),
    ),
  );

  $("campaigns-range").textContent = total ? `(${offset + 1} з ${offset + campaigns.length}, усього ${total})` : "";
  $("prev").disabled = page === 0;
  $("next").disabled = offset + PAGE_SIZE >= total;
  $("campaign-list").replaceChildren(
    ...campaigns.map((campaign, i) => renderCampaign(offset + i, campaign, ...details[i], latest.timestamp)),
  );
  if (!total) $("campaign-list").textContent = "Кампаній ще немає";
}

function renderCampaign(id, campaign, state, contribution, now) {
  const node = document.createElement("div");
  node.className = "campaign";

  const deadline = new Date(Number(campaign.deadline) * 1000).toLocaleString("uk-UA");
  const left = Number(campaign.deadline) - now;
  const timing = left > 0 ? `до ${deadline}, залишилось ${Math.ceil(left / 60)} хв` : `завершилась ${deadline}`;
  const stateIndex = Number(state);

  node.innerHTML = `
    <div><b>#${id} <span class="title"></span></b>
      <span class="state state-${stateIndex}">${STATES[stateIndex]}</span></div>
    <div>Зібрано ${eth(campaign.raised)} з ${eth(campaign.goal)} ETH, ваш внесок ${eth(contribution)} ETH</div>
    <div class="meta">Автор ${short(campaign.creator)}, ${timing}</div>
    <div class="actions">
      <input class="amount" placeholder="Сума, ETH" size="9" />
      <button class="contribute">Внести</button>
      <button class="refund">Повернути внесок</button>
      <button class="claim">Отримати винагороду</button>
    </div>`;
  node.querySelector(".title").textContent = campaign.title;

  // The list is re-rendered on every new event, so typed amounts are kept outside the DOM
  const amount = node.querySelector(".amount");
  amount.value = typedAmounts.get(id) ?? "";
  amount.oninput = () => typedAmounts.set(id, amount.value);

  const { crowdfunding } = contracts;
  node.querySelector(".contribute").onclick = () =>
    send(
      `Внесок у #${id}`,
      () => crowdfunding.contribute(id, { value: ethers.parseEther(amount.value.trim().replace(",", ".") || "0") }),
      () => typedAmounts.delete(id),
    );
  node.querySelector(".refund").onclick = () => send(`Повернення внеску з #${id}`, () => crowdfunding.refund(id));
  node.querySelector(".claim").onclick = () => send(`Винагорода за #${id}`, () => crowdfunding.claimReward(id));

  if (campaign.creator.toLowerCase() === account.toLowerCase()) {
    const withdraw = document.createElement("button");
    withdraw.textContent = "Забрати кошти";
    withdraw.onclick = () => send(`Виплата автору з #${id}`, () => crowdfunding.withdraw(id));
    node.querySelector(".actions").append(withdraw);
  }

  return node;
}

$("connect").onclick = connect;
$("switch").onclick = switchNetwork;
$("prev").onclick = () => {
  page--;
  refresh();
};
$("next").onclick = () => {
  page++;
  refresh();
};
$("approve").onclick = () =>
  send("Схвалення автора", () => contracts.registry.approveCreator($("creator-address").value.trim(), $("creator-name").value));
$("revoke").onclick = () =>
  send("Відкликання автора", () => contracts.registry.revokeCreator($("creator-address").value.trim()));
$("pause").onclick = () => send("Призупинення", () => contracts.crowdfunding.pause());
$("unpause").onclick = () => send("Відновлення", () => contracts.crowdfunding.unpause());
$("create-button").onclick = () =>
  send("Створення кампанії", () => {
    const goal = ethers.parseEther($("goal").value.trim().replace(",", ".") || "0");
    const duration = Math.round(Number($("duration").value) * 60);
    return contracts.crowdfunding.createCampaign($("title").value, goal, duration);
  });

// eth_accounts never opens a wallet popup and is empty until the site has been allowed once
window.ethereum
  ?.request({ method: "eth_accounts" })
  .then((accounts) => accounts.length > 0 && connect())
  .catch(() => {});
