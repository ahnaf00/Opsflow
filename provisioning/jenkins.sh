#!/usr/bin/env bash
# Jenkins LTS as code: package + plugins (plugins.txt) + config (JCasC). Safe to re-run.
set -euo pipefail
: "${JENKINS_ADMIN_PASSWORD:?Set JENKINS_ADMIN_PASSWORD on the host before vagrant up}"
PM_VERSION="2.13.2"   # plugin-installation-manager-tool release
export DEBIAN_FRONTEND=noninteractive

# Java 21 + Jenkins package
apt-get install -y fontconfig openjdk-21-jre-headless
install -d /etc/apt/keyrings
curl -fsSL -o /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  > /etc/apt/sources.list.d/jenkins.list
apt-get update -y
apt-get install -y jenkins
systemctl stop jenkins

# Plugins from jenkins/plugins.txt
curl -fsSL -o /opt/jenkins-plugin-manager.jar \
  "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/${PM_VERSION}/jenkins-plugin-manager-${PM_VERSION}.jar"
java -jar /opt/jenkins-plugin-manager.jar --war /usr/share/java/jenkins.war \
  --plugin-download-directory /var/lib/jenkins/plugins --plugin-file /vagrant/jenkins/plugins.txt
chown -R jenkins:jenkins /var/lib/jenkins/plugins

# JCasC config
install -d -o jenkins -g jenkins /var/lib/jenkins/casc
install -m 640 -o jenkins -g jenkins /vagrant/jenkins/casc.yaml /var/lib/jenkins/casc/jenkins.yaml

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
for i in $(seq 1 60); do curl -fsS -o /dev/null http://localhost:8080/login && break; sleep 5; done
echo "jenkins: up on http://192.168.56.10:8080"