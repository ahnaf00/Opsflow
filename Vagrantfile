# DEV environment: one Ubuntu VM running single-node K3s and Jenkins.
# Rebuild: vagrant destroy -f && vagrant up   (no manual steps)

VM_IP     = "192.168.56.10"
VM_CPUS   = 4
VM_MEMORY = 8192   # MB. Raise to 10240+ if Prometheus/Grafana run in this VM (Day 4).

Vagrant.configure("2") do |config|
  config.vm.box      = "bento/ubuntu-22.04"
  config.vm.hostname = "opsflow-dev"
  config.vm.network "private_network", ip: VM_IP

  config.vm.provider "virtualbox" do |vb|
    vb.name   = "opsflow-dev-practice"
    vb.cpus   = VM_CPUS
    vb.memory = VM_MEMORY
  end

  config.vm.provision "shell", path: "provisioning/bootstrap.sh"
  config.vm.provision "shell", path: "provisioning/k3s.sh", env: { "NODE_IP" => VM_IP }
  config.vm.provision "shell", path: "provisioning/docker.sh"

  # Secrets stay on the host, outside the repo (scripts/practice/init.sh and sync.sh write them)
  config.vm.provision "secrets-dir", type: "shell",
    inline: "rm -rf /home/vagrant/.opsflow && install -d -m 700 -o vagrant -g vagrant /home/vagrant/.opsflow"
  Dir.glob(File.join(File.expand_path("~/.opsflow-practice"), "*")).select { |f| File.file?(f) && !f.end_with?(".pub") }.sort.each do |f|
    name = File.basename(f)
    config.vm.provision "secret-#{name}", type: "file", source: f, destination: "/home/vagrant/.opsflow/#{name}"
  end

  config.vm.provision "jenkins", type: "shell", path: "provisioning/jenkins.sh",
    env: { "JENKINS_ADMIN_PASSWORD" => ENV.fetch("JENKINS_ADMIN_PASSWORD", "") }
  # Only for scripts/practice/sync.sh: new PROD address and keys. Stays before monitoring: Vagrant runs in this order
  config.vm.provision "secrets", type: "shell", run: "never", path: "provisioning/secrets.sh"

  config.vm.provision "monitoring", type: "shell",
    inline: "cd /vagrant && KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash scripts/monitoring/deploy.sh"
end
