# STRATA: watch store frontend (IPT DevOps project)

The website for our e-commerce app: home, shop, product page, bag, sign up / log in, checkout and orders.
Plain HTML, CSS and JavaScript, so there's nothing to install or build.

```
services/gateway/public/
  index.html   page shell: header, menu, footer, bag
  styles.css   all styling
  app.js       pages, bag, checkout, scroll animations (GSAP + Lenis from a CDN)
  api.js       calls /api/users, /api/products, /api/orders; uses demo data until those services exist
```

The backend services aren't built yet, so the site runs on built-in demo data. Accounts, bag and orders are saved in
the browser. The footer shows **Demo data (API offline)**. When the user, product and order services answer on `/api`,
it switches to **API live** by itself.

## Services

| Folder | Owner | What it is | Port (inside Docker) | Database |
|---|---|---|---|---|
| `services/gateway` | Member 1 | nginx: serves the website, forwards `/api/...` | 8080 (host 8088) | none |
| `services/user` | Member 2 | Node.js: register, login | 3001 | `user_db` (host 5433) |
| `services/product` | Member 3 | Node.js: product catalog | 3002 | `product_db` (host 5434) |
| `services/order` | Member 4 | Node.js: orders | 3003 | `order_db` (host 5435) |

The user, product and order services are starters: `GET /health` works and every other route returns 501,
so the site keeps using demo data until each service is built. Each folder's README lists its planned API.

### Run everything with Docker

```bash
cp .env.example .env        # then change the passwords
docker compose up --build
```
Open http://localhost:8088. Check a service: `docker compose exec user wget -qO- localhost:3001/health`.

## Run on your laptop

```bash
cd services/gateway/public
python3 -m http.server 8080
```
Open http://localhost:8080.

## Push to GitHub

```bash
git checkout -b feature/<your-name>-frontend
git add .
git commit -m "Add STRATA frontend"
git push -u origin feature/<your-name>-frontend
```
Then open a pull request on GitHub (what changed, why, how you tested it).

## Test on your own EC2

1. **Launch an instance** (AWS console, with your own IAM user):
   - AMI: Ubuntu 24.04, type `t3.micro`, region `ap-south-1`
   - Key pair: create one and download the `.pem`
   - Security group: SSH `22` from **My IP** only, HTTP `80` from anywhere
2. **Connect**
   ```bash
   chmod 400 ~/Downloads/<your-key>.pem
   ssh -i ~/Downloads/<your-key>.pem ubuntu@<ec2-public-ip>
   ```
3. **Install nginx and put the site on it**
   ```bash
   sudo apt update && sudo apt install -y nginx git
   git clone -b feature/<your-name>-frontend https://github.com/<org>/<repo>.git
   sudo rm -rf /var/www/html/*
   sudo cp -r <repo>/services/gateway/public/* /var/www/html/
   ```
4. Open `http://<ec2-public-ip>` in your browser.
5. **After a new push:**
   ```bash
   cd <repo> && git pull && sudo cp -r services/gateway/public/* /var/www/html/
   ```
6. **Stop the instance when you're done** to save credits.

## Notes

- Product photos are free Unsplash stand-ins loaded from `images.unsplash.com`. Some show the original maker's name
  on the dial, so replace them with our own photos before the final demo (`img` field in `api.js`).
- Fonts, GSAP and Lenis load from CDNs, so the EC2 instance and the browser need internet access.
# IPT_9-10
