# -*- mode: ruby -*-
require "base64"
require "ipaddr"

def lab_setting(name, default = "")
  value = ENV.fetch(name, "").strip
  value.empty? ? default : value
end

def lab_resource(name, default, maximum)
  value = lab_setting(name, default.to_s)
  unless value.match?(/\A[1-9][0-9]*\z/) && value.to_i <= maximum
    abort "#{name} deve ser um inteiro entre 1 e #{maximum}."
  end

  value.to_i
end

def lab_box(name, default)
  value = lab_setting(name, default)
  unless value.match?(/\A[\w.-]+(?:\/[\w.-]+)?\z/) && !value.split("/").any? { |part| [".", ".."].include?(part) }
    abort "#{name} deve ser o nome de uma box, como local/windows-server-2022."
  end

  value
end

def lab_public_key
  path = lab_setting("LAB_SSH_PUBLIC_KEY")
  if path.empty? && Dir.home
    path = %w[id_ed25519.pub id_ecdsa.pub id_rsa.pub].map { |name| File.join(Dir.home, ".ssh", name) }
      .find { |candidate| File.file?(candidate) && File.readable?(candidate) }
  end
  return "" if path.nil?

  path = File.expand_path(path, __dir__)
  abort "LAB_SSH_PUBLIC_KEY deve indicar um arquivo .pub legivel." unless File.extname(path) == ".pub" && File.file?(path)

  lines = File.binread(path, 16_385).strip.lines
  _, type, payload = lines.first.to_s.match(/\A([a-z0-9@._+-]+)[ \t]+([A-Za-z0-9+\/=]+)(?:[ \t]+[^\r\n]*)?\z/).to_a
  if lines.size != 1 || payload.nil? || payload.bytesize > 16_384
    abort "LAB_SSH_PUBLIC_KEY deve conter uma unica chave publica OpenSSH."
  end

  blob = Base64.strict_decode64(payload)
  unless blob.unpack1("N") == type.bytesize && blob.byteslice(4, type.bytesize) == type
    abort "LAB_SSH_PUBLIC_KEY deve conter uma chave publica OpenSSH valida."
  end

  Base64.strict_encode64("#{type} #{payload}")
rescue ArgumentError, SystemCallError
  abort "LAB_SSH_PUBLIC_KEY deve indicar uma chave publica OpenSSH legivel e valida."
end

prefix = lab_setting("LAB_NETWORK", "192.168.56")
private_ranges = %w[10.0.0.0/8 172.16.0.0/12 192.168.0.0/16]
unless prefix.match?(/\A(?:0|[1-9][0-9]{0,2})(?:\.(?:0|[1-9][0-9]{0,2})){2}\z/) &&
       prefix.split(".").all? { |octet| octet.to_i <= 255 } &&
       prefix != "10.0.2" && private_ranges.any? { |range| IPAddr.new(range).include?("#{prefix}.0") }
  abort "LAB_NETWORK deve ser um prefixo IPv4 privado com tres octetos, diferente de 10.0.2."
end

bridge_enabled = lab_setting("LAB_ENABLE_BRIDGE", "false")
bridge_interface = lab_setting("LAB_BRIDGE_INTERFACE")
abort "LAB_ENABLE_BRIDGE aceita true ou false." unless %w[true false].include?(bridge_enabled)
if bridge_enabled == "true" && (bridge_interface.empty? || bridge_interface.match?(/[[:cntrl:]]/))
  abort "Informe em LAB_BRIDGE_INTERFACE o nome da interface listado por VBoxManage list bridgedifs."
end

linux_box = lab_box("LAB_LINUX_BOX", "bento/ubuntu-24.04")
windows_box = lab_box("LAB_WINDOWS_BOX", "local/windows-server-2022")
windows_user = lab_setting("LAB_WINDOWS_USER", "Administrator")
windows_password = ENV.fetch("LAB_WINDOWS_PASSWORD", "C@57r0n").strip
unless windows_user.match?(/\A[[:alnum:]_.-]{1,20}\z/)
  abort "LAB_WINDOWS_USER deve ser o nome simples da conta administrativa local."
end
if windows_password.match?(/[[:cntrl:]]/) || %w[vagrant administrator].include?(windows_password.downcase)
  abort "LAB_WINDOWS_PASSWORD deve conter a senha exclusiva da box, sem caracteres de controle."
end

ssh_key = lab_public_key
machines = {
  "opc-server" => { os: :linux, octet: 150, ram: 2048, setting: "OPC" },
  #"cognite-extractor" => { os: :windows, octet: 160, ram: 6144, setting: "EXTRACTOR" },
  "monitoring" => { os: :linux, octet: 151, ram: 4096, setting: "MONITORING" }
}

Vagrant.configure("2") do |config|
  config.vm.synced_folder ".", "/vagrant", disabled: true

  machines.each do |name, spec|
    ip = "#{prefix}.#{spec.fetch(:octet)}"
    setting = spec.fetch(:setting)
    cpu = lab_resource("LAB_#{setting}_CPU", 2, 32)
    memory = lab_resource("LAB_#{setting}_MEMORY", spec.fetch(:ram), 2_147_483_647)

    config.vm.define name do |machine|
      machine.vm.hostname = name
      machine.vm.network "private_network", ip: ip, netmask: "255.255.255.0", adapter: 2
      if bridge_enabled == "true"
        machine.vm.network "public_network", bridge: bridge_interface, adapter: 3,
          use_dhcp_assigned_default_route: false
        machine.trigger.before :up, :reload do |trigger|
          trigger.ruby do |_env, guest|
            available = guest.provider.driver.read_bridged_interfaces.any? do |interface|
              interface[:name].casecmp?(bridge_interface) && !%w[Down Unknown].include?(interface[:status])
            end
            abort "LAB_BRIDGE_INTERFACE indisponivel: #{bridge_interface}. Consulte VBoxManage list bridgedifs." unless available
          end
        end
      end

      machine.vm.provider "virtualbox" do |virtualbox|
        virtualbox.gui = false
        virtualbox.cpus = cpu
        virtualbox.memory = memory
        # Remove um bridge anterior ao voltar para a configuracao padrao.
        virtualbox.customize ["modifyvm", :id, "--nic3", "none"] if bridge_enabled == "false"
      end

      if spec.fetch(:os) == :windows
        machine.vm.box = windows_box
        machine.vm.box_check_update = false
        machine.vm.guest = :windows
        machine.vm.communicator = :winrm
        machine.vm.boot_timeout = 900
        machine.winrm.host = "127.0.0.1"
        machine.winrm.username = windows_user
        machine.winrm.password = windows_password
        machine.winrm.transport = :negotiate
        machine.vm.network "forwarded_port", id: "winrm", guest: 5985, host: 55985,
          host_ip: "127.0.0.1", guest_ip: "10.0.2.15", auto_correct: true
        machine.vm.network "forwarded_port", id: "winrm-ssl", guest: 5986, host: 55986, disabled: true
        machine.vm.network "forwarded_port", id: "ssh", guest: 22, host: 2222, disabled: true

        if windows_password.strip.empty?
          machine.trigger.before :up, :reload, :provision, :resume do |trigger|
            trigger.warn = "Defina LAB_WINDOWS_PASSWORD com a senha da sua box Windows antes deste comando."
            trigger.abort = 1
          end
        end
        machine.trigger.before :up do |trigger|
          trigger.ruby do |_env, guest|
            abort "Registre a box Windows local #{windows_box} para VirtualBox. Consulte docs/architecture.md." unless guest.box
          end
        end

        # A box usa o administrador local integrado, ja elevado na sessao WinRM.
        machine.vm.provision "shell", path: "infrastructure/windows/Bootstrap.ps1",
          privileged: false, env: { "LAB_GUEST_IP" => ip, "LAB_PRIVATE_SUBNET" => "#{prefix}.0/24",
                                    "LAB_GUEST_HOSTNAME" => name }
      else
        machine.vm.box = linux_box
        machine.ssh.username = "vagrant"
        machine.ssh.insert_key = true
        machine.vm.provision "shell", path: "infrastructure/linux/bootstrap.sh",
          env: { "LAB_SSH_KEY_BASE64" => ssh_key }
      end
    end
  end
end
