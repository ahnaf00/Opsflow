#!/usr/bin/env bash
# Jenkins LTS as code: package + plugins (plugins.txt) + config (JCasC). Safe to re-run.
set -euo pipefail
# Admin password: from the host folder ~/.opsflow-practice (scripts/practice/init.sh), or JENKINS_ADMIN_PASSWORD
pwfile=/home/vagrant/.opsflow/jenkins-admin-password
if [ -z "${JENKINS_ADMIN_PASSWORD:-}" ] && [ -s "$pwfile" ]; then JENKINS_ADMIN_PASSWORD="$(tr -d '\r\n' < "$pwfile")"; fi
: "${JENKINS_ADMIN_PASSWORD:?Run scripts/practice/init.sh on the host before vagrant up}"
PM_VERSION="2.13.2"   # plugin-installation-manager-tool release
. /vagrant/provisioning/retry.sh

# Java 21 + Jenkins package
retry $APT install -y fontconfig openjdk-21-jre-headless
install -d /etc/apt/keyrings
retry curl -fsSL --connect-timeout 20 -o /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  > /etc/apt/sources.list.d/jenkins.list
retry $APT update -y
retry $APT install -y jenkins
systemctl stop jenkins

# Plugins from jenkins/plugins.txt
retry curl -fsSL --connect-timeout 20 -o /opt/jenkins-plugin-manager.jar \
  "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/${PM_VERSION}/jenkins-plugin-manager-${PM_VERSION}.jar"
retry java -jar /opt/jenkins-plugin-manager.jar --war /usr/share/java/jenkins.war \
  --plugin-download-directory /var/lib/jenkins/plugins --plugin-file /vagrant/jenkins/plugins.txt
chown -R jenkins:jenkins /var/lib/jenkins/plugins

# JCasC config
install -d -o jenkins -g jenkins /var/lib/jenkins/casc
install -m 640 -o jenkins -g jenkins /vagrant/jenkins/casc.yaml /var/lib/jenkins/casc/jenkins.yaml

# Pipeline credentials and the PROD address (casc.yaml reads them)
bash /vagrant/provisioning/secrets.sh

# Service settings: no setup wizard, JCasC path, admin password (root-only file, never in Git)
install -d /etc/systemd/system/jenkins.service.d
cat > /etc/systemd/system/jenkins.service.d/override.conf <<EOF
[Service]
Environment="JAVA_OPTS=-Djava.awt.headless=true -Djenkins.install.runSetupWizard=false"
Environment="CASC_JENKINS_CONFIG=/var/lib/jenkins/casc/jenkins.yaml"
Environment="JENKINS_ADMIN_PASSWORD=${JENKINS_ADMIN_PASSWORD}"
EOF
chmod 600 /etc/systemd/system/jenkins.service.d/override.conf

# Jenkins can build images and reach the DEV cluster
usermod -aG docker jenkins
# Jenkins may import its built images into K3s (load-images.sh) and nothing else as root

echo 'jenkins ALL=(root) NOPASSWD: /usr/local/bin/k3s ctr images import -, /usr/local/bin/k3s ctr images ls' \
  > /etc/sudoers.d/jenkins-k3s-import
chmod 440 /etc/sudoers.d/jenkins-k3s-import

install -d -o jenkins -g jenkins /var/lib/jenkins/.kube
install -m 600 -o jenkins -g jenkins /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config

systemctl daemon-reload
systemctl enable jenkins
systemctl restart jenkins
for i in $(seq 1 60); do curl -fsS -o /dev/null http://localhost:8080/login 2>/dev/null && break; sleep 5; done
curl -fsS -o /dev/null http://localhost:8080/login || { journalctl -u jenkins -n 40 --no-pager; exit 1; }
echo "jenkins: up on http://192.168.56.10:8080"
