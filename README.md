# Краудфандинг із поверненням коштів

Три смарт-контракти Solidity та вебсторінка для краудфандингу в ETH. Автор кампанії задає ціль і тривалість. Якщо до дедлайну зібрано не менше цілі, автор забирає кошти, а вкладники отримують токени винагороди CRWD; інакше кожен вкладник повертає свій внесок. Усі виплати отримувач забирає сам окремою транзакцією.

| Контракт | Призначення |
|---|---|
| `CreatorRegistry` | реєстр авторів: модератор схвалює та відкликає авторів |
| `Crowdfunding` | кампанії, внески, виплата автору, повернення внесків, винагороди, аварійна пауза |
| `RewardToken` | ERC-20 токен CRWD, карбувати його може лише `Crowdfunding` |

Ролі: адміністратор (`DEFAULT_ADMIN_ROLE`, `PAUSER_ROLE`), модератор (`MODERATOR_ROLE` реєстру), автор (схвалений у реєстрі), вкладник (будь-який акаунт).

## Розгортання в Sepolia

| Контракт | Адреса |
|---|---|
| `CreatorRegistry` | [0xf2ccaf950700d5148525D0bb7d71E84376A9E561](https://sepolia.etherscan.io/address/0xf2ccaf950700d5148525D0bb7d71E84376A9E561#code) |
| `RewardToken` | [0x8237F9AdFa5fb7f3468D168c51B36820F35df731](https://sepolia.etherscan.io/address/0x8237F9AdFa5fb7f3468D168c51B36820F35df731#code) |
| `Crowdfunding` | [0xAf3A2943033b4e02Eb2acDA3EE3E68FE6ABeFaf4](https://sepolia.etherscan.io/address/0xAf3A2943033b4e02Eb2acDA3EE3E68FE6ABeFaf4#code) |

Вебсторінка: <https://nurebilousanton.github.io/tbtmn-pz2-crowdfunding/> (потрібен MetaMask у мережі Sepolia).

## Запуск

Потрібні [Foundry](https://getfoundry.sh), [just](https://github.com/casey/just), Python 3 та [uv](https://docs.astral.sh/uv/) для Slither.

```sh
git clone --recurse-submodules <url>
cp .env.example .env   # ключі лише тестових гаманців
just test              # тести, зокрема фазинг та інваріанти
just coverage          # покриття рядків і гілок
just gas               # газ по функціях
just slither           # статичний аналіз
```

Локально: `anvil` в окремому терміналі, далі `just deploy-local` і `just serve`, сторінка відкривається на <http://localhost:8000>. У MetaMask додається мережа `http://127.0.0.1:8545` (chain id 31337) та імпортуються ключі тестових акаунтів anvil.

Sepolia: змінні з `.env` мають бути в оточенні (наприклад, `set -a; . ./.env; set +a`), далі `just deploy-sepolia`. Сценарій від двох акаунтів: `just demo start`, а через 3 хвилини `just demo finish`.

## Структура

- `src/`: контракти та інтерфейси, через які вони викликають один одного;
- `test/`: модульні тести, фазинг, інваріанти, тест на газ, атака повторного входу (`test/attack/` містить навмисно вразливу копію та контракт-атакувальник);
- `script/`: розгортання та демонстраційний сценарій;
- `web/`: сторінка на ethers.js, ABI та адреси розгортань;
- `results/`: звіти про газ до та після оптимізацій.
